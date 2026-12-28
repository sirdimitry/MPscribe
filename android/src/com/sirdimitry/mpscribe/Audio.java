package com.sirdimitry.mpscribe;
import android.media.*;import java.io.*;import java.nio.*;import java.util.Arrays;
import com.k2fsa.sherpa.onnx.*;
final class Audio {
 static final int RATE=16000,MAX=RATE*60*30;
 static final class Floats{float[] a=new float[RATE*10];int n;void add(float v)throws IOException{if(n>=MAX)throw new IOException("Аудио длиннее 30 минут");if(n==a.length)a=Arrays.copyOf(a,Math.min(MAX,a.length*2));a[n++]=v;}float[] get(){return Arrays.copyOf(a,n);}}
 static class Resample{int rate;double pos;long frame;float prev;boolean first=true;final Floats dest;
 Resample(int r,Floats d){rate=r;dest=d;}
 void push(float v)throws IOException{if(first){prev=v;first=false;}while(pos<=frame){float y=frame==0?v:prev+(v-prev)*(float)(pos-(frame-1));dest.add(Math.max(-1,Math.min(1,y)));pos+=(double)rate/RATE;}prev=v;frame++;}}
 static void pcm(ByteBuffer b,int channels,int encoding,Resample res)throws IOException{b.order(ByteOrder.LITTLE_ENDIAN);int bytes=encoding==AudioFormat.ENCODING_PCM_FLOAT?4:2; if(encoding!=AudioFormat.ENCODING_PCM_FLOAT&&encoding!=AudioFormat.ENCODING_PCM_16BIT)throw new IOException("Неподдерживаемый PCM");while(b.remaining()>=channels*bytes){float v=0;for(int i=0;i<channels;i++)v+=bytes==4?b.getFloat():b.getShort()/32768f;res.push(v/channels);}}
 static float[] decode(File file,Models.Cancel cancel)throws Exception {
 MediaExtractor extractor=new MediaExtractor();MediaCodec codec=null;Floats out=new Floats();
 try{extractor.setDataSource(file.getAbsolutePath());MediaFormat fmt=null;for(int i=0;i<extractor.getTrackCount();i++){MediaFormat f=extractor.getTrackFormat(i);String type=f.getString(MediaFormat.KEY_MIME);if(type!=null&&type.startsWith("audio/")){fmt=f;extractor.selectTrack(i);break;}}
 if(fmt==null)throw new IOException("Звуковая дорожка не найдена");String mime=fmt.getString(MediaFormat.KEY_MIME);int rate=fmt.getInteger(MediaFormat.KEY_SAMPLE_RATE),channels=fmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT),enc=AudioFormat.ENCODING_PCM_16BIT;
 if(rate<=0||channels<1||channels>8)throw new IOException("Некорректный формат аудио");Resample res=new Resample(rate,out);
 if("audio/raw".equals(mime)){if(fmt.containsKey(MediaFormat.KEY_PCM_ENCODING))enc=fmt.getInteger(MediaFormat.KEY_PCM_ENCODING);ByteBuffer b=ByteBuffer.allocate(262144);while(!cancel.stopped()){b.clear();int n=extractor.readSampleData(b,0);if(n<0)break;b.position(0);b.limit(n);pcm(b,channels,enc,res);extractor.advance();}}
 else{codec=MediaCodec.createDecoderByType(mime);codec.configure(fmt,null,null,0);codec.start();boolean input=false,eos=false;MediaCodec.BufferInfo info=new MediaCodec.BufferInfo();long last=System.nanoTime();while(!eos&&!cancel.stopped()){
 if(!input){int index=codec.dequeueInputBuffer(10000);if(index>=0){ByteBuffer b=codec.getInputBuffer(index);b.clear();int n=extractor.readSampleData(b,0);if(n<0){codec.queueInputBuffer(index,0,0,0,MediaCodec.BUFFER_FLAG_END_OF_STREAM);input=true;}else{codec.queueInputBuffer(index,0,n,extractor.getSampleTime(),0);extractor.advance();}last=System.nanoTime();}}
 int index=codec.dequeueOutputBuffer(info,10000);if(index==MediaCodec.INFO_OUTPUT_FORMAT_CHANGED){MediaFormat f=codec.getOutputFormat();int nr=f.getInteger(MediaFormat.KEY_SAMPLE_RATE);channels=f.getInteger(MediaFormat.KEY_CHANNEL_COUNT);if(f.containsKey(MediaFormat.KEY_PCM_ENCODING))enc=f.getInteger(MediaFormat.KEY_PCM_ENCODING);if(out.n==0)res=new Resample(nr,out);else if(nr!=res.rate)throw new IOException("Изменение частоты звука");last=System.nanoTime();}
 else if(index>=0){ByteBuffer b=codec.getOutputBuffer(index);if(b!=null&&info.size>0){b.position(info.offset);b.limit(info.offset+info.size);pcm(b.slice(),channels,enc,res);}eos=(info.flags&MediaCodec.BUFFER_FLAG_END_OF_STREAM)!=0;codec.releaseOutputBuffer(index,false);last=System.nanoTime();}
 if(System.nanoTime()-last>15_000_000_000L)throw new IOException("Таймаут декодирования аудио");}}
 if(cancel.stopped())throw new InterruptedIOException();if(out.n==0)throw new IOException("Пустое аудио");return out.get();
 }finally{if(codec!=null){try{codec.stop();}catch(Exception ignored){}codec.release();}extractor.release();}}
 static float rms(float[] a,int s,int e){double sum=0;for(int i=s;i<e;i++)sum+=a[i]*a[i];return (float)Math.sqrt(sum/Math.max(1,e-s));}
 static String transcribe(float[] a,OfflineRecognizer recognizer,Models.Progress progress,Models.Cancel cancel)throws Exception{
 if(rms(a,0,a.length)<0.00015f)return "";StringBuilder result=new StringBuilder();int start=0;int blockChars=0;
 while(start<a.length){if(cancel.stopped())throw new InterruptedIOException();int end=Math.min(a.length,start+RATE*20);if(end<a.length){int lo=Math.min(end,start+RATE*12),best=end;float min=Float.MAX_VALUE;for(int i=lo;i+1600<=end;i+=800){float value=rms(a,i,i+1600);if(value<min){min=value;best=i+800;}}end=best;}
 float[] segment=Arrays.copyOfRange(a,start,end);if(rms(segment,0,segment.length)>0.00015f){float peak=0;for(float x:segment)peak=Math.max(peak,Math.abs(x));if(peak>0&&peak<0.25f){float gain=Math.min(5f,0.5f/peak);for(int i=0;i<segment.length;i++)segment[i]*=gain;}
 OfflineStream stream=recognizer.createStream();try{stream.acceptWaveform(segment,RATE);recognizer.decode(stream);String t=recognizer.getResult(stream).getText().trim();if(!t.isEmpty()){if(result.length()>0){int left=Math.max(0,start-RATE/4),right=Math.min(a.length,start+RATE/4);boolean pause=rms(a,left,right)<.009f;if(pause&&blockChars>=110){result.append("\n\n");blockChars=0;}else result.append(' ');}result.append(t);blockChars+=t.length();}}finally{stream.release();}}start=end;progress.report(100*start/a.length);}
 return Paragraphs.format(result.toString());}
}
