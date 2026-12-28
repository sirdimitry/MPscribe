package com.sirdimitry.mpscribe;
public class ParagraphsTest {
 static void check(boolean ok,String msg){if(!ok)throw new AssertionError(msg);}
 static String normalized(String s){return s.trim().replaceAll("\\s+"," ");}
 public static void main(String[] args) {
 String a="Короткое сообщение. Всё хорошо.";check(a.equals(Paragraphs.format(a)),"short");
 String unit="Сегодня мы проверили, как работает новое приложение. Оно обрабатывает голосовые сообщения прямо на телефоне. Результат можно прочитать, исправить и отправить обратно. ";
 String longText=(unit+unit+unit+unit).trim();String result=Paragraphs.format(longText);check(result.contains("\n\n"),"long paragraph");check(normalized(result).equals(normalized(longText)),"no changed words");
 String longSentence=("Длинная фраза без точки, ".repeat(40)).trim();String r=Paragraphs.format(longSentence);check(r.contains("\n\n"),"long sentence");check(normalized(r).equals(normalized(longSentence)),"long sentence preserved");
 check(Paragraphs.format("Первый блок.\n\nВторой блок.").equals("Первый блок.\n\nВторой блок."),"explicit paragraph");
 check(Paragraphs.format(result).equals(result),"idempotence");
 System.out.println("PASS: short, long, paragraph boundaries, no changed text, idempotent");
 }
}
