package com.sirdimitry.mpscribe;
import java.io.*; import java.net.*; import java.security.*; import java.util.*; import javax.net.ssl.HttpsURLConnection;
import android.content.Context;
import com.k2fsa.sherpa.onnx.*;
final class Models {
 static final class Part { final String name,sha; final long size; Part(String n,long s,String h){name=n;size=s;sha=h;} }
 static final class Model {
  final String id,title,desc,repo,rev; final Part[] parts;
  Model(String i,String t,String d,String r,String v,Part...p){id=i;title=t;desc=d;repo=r;rev=v;parts=p;}
  long bytes(){long n=0;for(Part p:parts)n+=p.size;return n;}
  File dir(Context c){return new File(c.getFilesDir(),"models/"+id);}
  boolean ready(Context c){File d=dir(c);if(!new File(d,"verified-"+rev).isFile())return false;for(Part p:parts)if(new File(d,p.name).length()!=p.size)return false;return true;}
  String path(Context c,int i){return new File(dir(c),parts[i].name).getAbsolutePath();}
 }
 static Part p(String n,long s,String h){return new Part(n,s,h);}
 static final Model GIGA=new Model("giga4","GigaAM v4 E2E","Русский и английский · CTC · с пунктуацией","gigaam-v4-onnx","d39e2a200f596315acef7003d246b65a73e9a327",
 p("model.int8.onnx",242080937L,"0f61ec8ca69517cb68e24531c5000053b80ab84cf7071cc294571edfae493462"),p("tokens.txt",843,"c6a37fab667d53c37e66835c90083808daa116c3993c5e93ce518b5a3896de6e"));
 static final Model PARA=new Model("parakeet","Parakeet TDT 0.6B v3","25 языков · автоматический язык","sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8","47ae16ffe8296c615b38407145d645adf5f9e8c0",
 p("encoder.int8.onnx",653312901,"269c3819b33395c9a85b68afa6378d76cb52ccb2f38cb9e657285c23e0a1ebe8"),p("decoder.int8.onnx",11845274,"0222a86147299d4dee90edf95b6d13827edb42ad8b7c9cf0b2582f030937c0b5"),p("joiner.int8.onnx",6355277,"cbd02f3696e9944970111fb439d9c3fd365a80374565f13f2b9c7007d253fc98"),p("tokens.txt",93939,"D58544679EA4BC6AC563D1F545EB7D474BD6CFA467F0A6E2C1DC1C7D37E3C35D"));
 static final Model WHISPER=new Model("whisper","Whisper large-v3-turbo","Многоязычная · требует больше памяти","sherpa-onnx-whisper-turbo","2ca6ff69fc878651b770880507669577ac41c2ff",
 p("turbo-encoder.int8.onnx",674716297,"b02dcdf54f348741e93fe732b67d933c8dcb6735655f710640143081db38878b"),p("turbo-decoder.int8.onnx",361080764,"20accd02388482eb3a46bd615631adfdc85e1eb2c7db9ea3f02a40ffe6b81547"),p("turbo-tokens.txt",816730,"B34B360DBB493E781E479794586D661700670D65564001F23024971D1F2FA126"));
 static final Model[] ALL={GIGA,PARA,WHISPER};
 static Model byId(String id){for(Model m:ALL)if(m.id.equals(id))return m;return GIGA;}
 interface Progress{void report(int percent);}
 interface Cancel{boolean stopped();}
 static String hex(byte[] data){StringBuilder b=new StringBuilder();for(byte v:data)b.append(String.format(Locale.ROOT,"%02x",v&255));return b.toString();}
 static boolean valid(File f,Part p)throws Exception{if(f.length()!=p.size)return false;MessageDigest md=MessageDigest.getInstance("SHA-256");try(InputStream in=new FileInputStream(f)){byte[] b=new byte[65536];int n;while((n=in.read(b))!=-1)md.update(b,0,n);}return hex(md.digest()).equalsIgnoreCase(p.sha);}
 static HttpsURLConnection connect(URL url)throws IOException{for(int i=0;i<8;i++){if(!"https".equals(url.getProtocol()))throw new IOException("HTTPS required");String h=url.getHost().toLowerCase(Locale.ROOT);if(!(h.equals("huggingface.co")||h.endsWith(".huggingface.co")||h.endsWith(".hf.co")||h.endsWith(".xethub.hf.co")))throw new IOException("Unexpected model host");HttpsURLConnection c=(HttpsURLConnection)url.openConnection();c.setInstanceFollowRedirects(false);c.setConnectTimeout(15000);c.setReadTimeout(20000);c.setRequestProperty("Accept-Encoding","identity");int code=c.getResponseCode();if(code>=300&&code<400){String loc=c.getHeaderField("Location");c.disconnect();if(loc==null)throw new IOException("No redirect");url=new URL(url,loc);continue;}if(code!=200){c.disconnect();throw new IOException("HTTP "+code);}return c;}throw new IOException("Too many redirects");}
 static void download(Context context,Model m,Progress progress,Cancel cancel)throws Exception{
 File dir=m.dir(context);if(!dir.exists()&&!dir.mkdirs())throw new IOException("Storage unavailable");long done=0;for(Part p:m.parts){
 if(cancel.stopped())throw new InterruptedIOException();File target=new File(dir,p.name);
 if(valid(target,p)){done+=p.size;progress.report((int)(100*done/m.bytes()));continue;}
 if(dir.getUsableSpace()<p.size+100_000_000L)throw new IOException("Недостаточно места");
 File temp=new File(dir,p.name+".part");HttpsURLConnection c=connect(new URL(m==GIGA?"https://huggingface.co/ai-babai/"+m.repo+"/resolve/"+m.rev+"/ctc-e2e/"+p.name:"https://huggingface.co/csukuangfj/"+m.repo+"/resolve/"+m.rev+"/"+p.name));long bytes=0;MessageDigest md=MessageDigest.getInstance("SHA-256");
 try(InputStream in=c.getInputStream();FileOutputStream out=new FileOutputStream(temp)){byte[] buffer=new byte[65536];int n;while((n=in.read(buffer))!=-1){if(cancel.stopped())throw new InterruptedIOException();bytes+=n;if(bytes>p.size)throw new IOException("Wrong model size");out.write(buffer,0,n);md.update(buffer,0,n);progress.report((int)(100*(done+bytes)/m.bytes()));}out.getFD().sync();}
 catch(Exception ex){temp.delete();throw ex;}finally{c.disconnect();}
 if(bytes!=p.size||!hex(md.digest()).equalsIgnoreCase(p.sha)){temp.delete();throw new IOException("Model checksum mismatch");}
 if(target.exists()&&!target.delete())throw new IOException("Cannot replace model file");if(!temp.renameTo(target))throw new IOException("Cannot save model");done+=p.size;}
 File marker=new File(dir,"verified-"+m.rev);try(FileOutputStream s=new FileOutputStream(marker)){s.write(1);s.getFD().sync();}progress.report(100);
 }
 static OfflineRecognizer open(Context c,Model m){OfflineModelConfig model=new OfflineModelConfig();model.setNumThreads(4);model.setProvider("cpu");model.setDebug(false);
 if(m==WHISPER){OfflineWhisperModelConfig w=new OfflineWhisperModelConfig();w.setEncoder(m.path(c,0));w.setDecoder(m.path(c,1));w.setTask("transcribe");w.setLanguage("");model.setWhisper(w);model.setTokens(m.path(c,2));}
 else if(m==GIGA){OfflineNemoEncDecCtcModelConfig n=new OfflineNemoEncDecCtcModelConfig();n.setModel(m.path(c,0));model.setNemo(n);model.setTokens(m.path(c,1));}else{OfflineTransducerModelConfig t=new OfflineTransducerModelConfig();t.setEncoder(m.path(c,0));t.setDecoder(m.path(c,1));t.setJoiner(m.path(c,2));model.setTransducer(t);model.setTokens(m.path(c,3));model.setModelType("nemo_transducer");}
 OfflineRecognizerConfig cfg=new OfflineRecognizerConfig();cfg.setModelConfig(model);cfg.setFeatConfig(new FeatureConfig(16000,m==GIGA?64:80,0f));cfg.setDecodingMethod("greedy_search");return new OfflineRecognizer(null,cfg);}
}
