package com.sirdimitry.mpscribe;
import java.text.BreakIterator;
import java.util.Locale;
final class Paragraphs {
 private static final int TARGET=310,MAX=420,MIN=110;
 private Paragraphs(){}
 static String format(String input){
  if(input==null||input.trim().isEmpty())return "";
  StringBuilder out=new StringBuilder();
  for(String raw:input.trim().split("\\n\\s*\\n")){
   String text=raw.trim().replaceAll("\\s+"," "); if(text.isEmpty())continue;
   BreakIterator it=BreakIterator.getSentenceInstance(Locale.forLanguageTag("ru"));it.setText(text);
   StringBuilder block=new StringBuilder();int a=it.first();
   for(int b=it.next();b!=BreakIterator.DONE;a=b,b=it.next()){
    String sentence=text.substring(a,b).trim();if(sentence.isEmpty())continue;
    if(block.length()>0&&(block.length()>=TARGET||block.length()+1+sentence.length()>MAX&&block.length()>=MIN||endsQuestion(block)&&block.length()>=MIN)){emit(out,block);}
    if(sentence.length()>MAX+100){
     int from=0;while(sentence.length()-from>MAX+100){int ideal=Math.min(sentence.length()-1,from+TARGET),end=findClause(sentence,from+200,Math.min(sentence.length()-1,from+MAX),ideal); if(end<=from)break;append(block,sentence.substring(from,end).trim());emit(out,block);from=end;}append(block,sentence.substring(from).trim());
    }else append(block,sentence);
   }
   emit(out,block);
  }
  return out.toString();
 }
 private static boolean endsQuestion(StringBuilder b){String s=b.toString().trim();return s.endsWith("?")||s.endsWith("?»")||s.endsWith("?\"");}
 private static int findClause(String s,int min,int max,int ideal){int best=-1,score=Integer.MAX_VALUE;for(int i=min;i<=max;i++){char prev=s.charAt(i-1);if(Character.isWhitespace(s.charAt(i))&&(prev==','||prev==';'||prev==':'||prev=='.'||prev=='!'||prev=='?')){int d=Math.abs(i-ideal);if(d<score){score=d;best=i;}}}if(best>=0)return best;for(int i=ideal;i>=min;i--)if(Character.isWhitespace(s.charAt(i)))return i;for(int i=ideal;i<=max;i++)if(Character.isWhitespace(s.charAt(i)))return i;return -1;}
 private static void append(StringBuilder b,String s){if(s.isEmpty())return;if(b.length()>0)b.append(' ');b.append(s);}
 private static void emit(StringBuilder out,StringBuilder b){if(b.length()==0)return;if(out.length()>0)out.append("\n\n");out.append(b);b.setLength(0);}
}
