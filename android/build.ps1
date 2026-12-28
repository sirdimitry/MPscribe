#requires -Version 7.0
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$jdk='C:\Program Files\Java\jdk-27.0.1.1'
$bt='D:\Android\Sdk\build-tools\36.1.0'
$android='D:\Android\Sdk\platforms\android-36\android.jar'
$env:JAVA_HOME=$jdk; $env:Path="$jdk\bin;$env:Path"
function step([string]$program,[string[]]$arguments){& $program @arguments; if($LASTEXITCODE -ne 0){throw "$program failed ($LASTEXITCODE)"}}
$aar='deps\sherpa-onnx-2.0.4.aar'
if((Get-FileHash $aar).Hash -ne '1A0408DD0B315E20C2F7A340476C56E5581E923F44E0DC38E9F7750640905EFC'){throw 'Invalid runtime digest'}
$kotlin=(Get-ChildItem "$env:USERPROFILE\.gradle\caches\modules-2\files-2.1\org.jetbrains.kotlin\kotlin-stdlib\2.2.0" -Filter 'kotlin-stdlib-2.2.0.jar' -Recurse | Select-Object -First 1).FullName
if(!$kotlin){throw 'Kotlin runtime not found'}
$work='build\work'
New-Item -ItemType Directory -Force $work,"$work\gen","$work\classes","$work\dex" | Out-Null
step "$bt\aapt2.exe" @('compile','--dir','res','-o',"$work\res.zip")
$manifest="AndroidManifest.xml"; if($env:MPSCRIBE_QA -eq "1"){$manifest="$work\qa-manifest.xml"; (Get-Content AndroidManifest.xml -Raw).Replace('<application android:label','<application android:debuggable="true" android:label') | Set-Content $manifest -Encoding utf8NoBOM}; step "$bt\aapt2.exe" @('link','-I',$android,'--manifest',$manifest,'--java',"$work\gen",'-A','assets','-o',"$work\base.apk","$work\res.zip")
$src=@(Get-ChildItem 'src',"$work\gen" -Recurse -Filter *.java|ForEach-Object FullName)
step "$jdk\bin\javac.exe" (@('--release','8','-encoding','UTF-8','-cp',"$android;deps\classes.jar;$kotlin",'-d',"$work\classes")+$src)
step "$jdk\bin\jar.exe" @('cf',"$work\program.jar",'-C',"$work\classes",'.')
step "$bt\d8.bat" @('--lib',$android,'--min-api','26','--output',"$work\dex","$work\program.jar","deps\classes.jar",$kotlin)
step 'python.exe' @('package.py',"$work\base.apk","$work\dex",$aar,"$work\unaligned.apk")
step "$bt\zipalign.exe" @('-P','16','-f','4',"$work\unaligned.apk","$work\aligned.apk")
$key='build\mpscribe-debug.jks'
if(!(Test-Path $key)){step "$jdk\bin\keytool.exe" @('-genkeypair','-keystore',$key,'-storepass','android','-keypass','android','-alias','mpscribe-debug','-keyalg','RSA','-keysize','2048','-validity','10000','-dname','CN=MPScribe Android Debug')}
step "$bt\apksigner.bat" @('sign','--ks',$key,'--ks-pass','pass:android','--key-pass','pass:android','--out','build\MPScribe-0.1.3.apk',"$work\aligned.apk")
step "$bt\apksigner.bat" @('verify','--verbose','build\MPScribe-0.1.3.apk')
Get-Item 'build\MPScribe-0.1.3.apk' | Select Name,Length
