package com.riyan.caturmaster;

/** Pilihan bahasa. ponytail: dua bahasa ditulis berpasangan di tempat pakai; pindah ke res/values bila jadi 3+. */
final class T {
  static boolean english;

  static String s(String indonesia, String inggris) {
    return english ? inggris : indonesia;
  }
}
