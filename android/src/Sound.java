package com.riyan.caturmaster;

import android.content.Context;
import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.AudioTrack;
import android.media.MediaPlayer;
import java.util.HashMap;
import java.util.Map;
import java.util.Random;

/** Musik + klip dari res/raw, efek pendek disintesis langsung. */
final class Sound {
  private static final int RATE = 22050;
  private final Context context;
  private final Map<String, AudioTrack> effects = new HashMap<>();
  private final Map<Integer, MediaPlayer> clips = new HashMap<>();
  private final MediaPlayer music;
  private float musicLevel, effectLevel; // 0..1

  Sound(Context context) {
    this.context = context;
    music = MediaPlayer.create(context, R.raw.backsound);
    if (music != null) {
      music.setLooping(true);
    }
    float[] b = new float[RATE * 3 / 2];
    tone(b, 660, 0, .06f, 2, .15f, 990);
    add("click", b, .08f);
    tone(b, 520, 0, .09f, 0, .25f, 780);
    add("select", b, .1f);
    tone(b, 150, 0, .16f, 1, .1f, 110);
    add("invalid", b, .17f);
    knock(b, 0);
    add("move", b, .12f);
    knock(b, 0);
    knock(b, .15f);
    add("castle", b, .28f);
    noise(b, 0, .28f, .6f, .75f);
    tone(b, 320, 0, .3f, 3, .22f, 45);
    add("capture", b, .31f);
    notes(b, .1f, 1, .12f, 880, 620, 880, 620);
    add("check", b, .55f);
    notes(b, .08f, 2, .28f, 523, 659, 784, 1047, 1319);
    add("promote", b, .6f);
    notes(b, .13f, 2, .3f, 523, 523, 784, 659, 784, 1047);
    add("win", b, 1.1f);
    tone(b, 700, 0, .2f, 0, .25f, 250);
    add("undo", b, .21f);
  }

  private static void knock(float[] b, float at) {
    noise(b, at, .07f, .3f, .8f);
    tone(b, 190, at, .1f, 0, .5f, 90);
  }

  private static void notes(float[] b, float gap, int wave, float volume, int... list) {
    for (int i = 0; i < list.length; i++) tone(b, list[i], i * gap, gap * 2.2f, wave, volume, list[i]);
  }

  /** wave: 0 sinus, 1 kotak, 2 segitiga, 3 gergaji. */
  private static void tone(float[] b, float freq, float at, float length, int wave, float volume, float slideTo) {
    int start = (int) (at * RATE), n = (int) (length * RATE);
    double phase = 0;
    for (int i = 0; i < n && start + i < b.length; i++) {
      float t = (float) i / n;
      phase = (phase + freq * Math.pow(slideTo / freq, t) / RATE) % 1;
      double v = wave == 0 ? Math.sin(2 * Math.PI * phase) : wave == 1 ? (phase < .5 ? 1 : -1)
          : wave == 2 ? 4 * Math.abs(phase - .5) - 1 : 2 * phase - 1;
      b[start + i] += (float) (v * volume * Math.pow(0.004, t) * Math.min(1, i / 40f));
    }
  }

  private static void noise(float[] b, float at, float length, float smooth, float volume) {
    Random random = new Random(7);
    int start = (int) (at * RATE), n = (int) (length * RATE);
    float low = 0;
    for (int i = 0; i < n && start + i < b.length; i++) {
      low += smooth * (random.nextFloat() * 2 - 1 - low);
      float fade = 1 - (float) i / n;
      b[start + i] += low * fade * fade * volume;
    }
  }

  private void add(String name, float[] mix, float length) {
    short[] pcm = new short[(int) (length * RATE)];
    for (int i = 0; i < pcm.length; i++) pcm[i] = (short) (Math.max(-1, Math.min(1, mix[i])) * 32000);
    java.util.Arrays.fill(mix, 0);
    try {
      AudioTrack track = new AudioTrack(
          new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME).build(),
          new AudioFormat.Builder().setSampleRate(RATE).setEncoding(AudioFormat.ENCODING_PCM_16BIT)
              .setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build(),
          pcm.length * 2, AudioTrack.MODE_STATIC, 0);
      track.write(pcm, 0, pcm.length);
      // sistem audio bisa menolak: lebih baik tanpa efek ini daripada aplikasi tertutup
      if (track.getState() == AudioTrack.STATE_INITIALIZED) effects.put(name, track);
      else track.release();
    } catch (RuntimeException unavailable) {
      // efek ini dilewati
    }
  }

  void fx(String name) {
    AudioTrack track = effects.get(name);
    if (effectLevel <= 0 || track == null) return;
    try {
      track.setVolume(effectLevel * effectLevel); // kuadrat: terasa rata di telinga
      track.stop();
      track.reloadStaticData();
      track.play();
    } catch (IllegalStateException lost) { // audio server restart: efek ini dibuang
      effects.remove(name).release();
    }
  }

  void clip(int id) {
    if (effectLevel <= 0) return;
    MediaPlayer p = clips.get(id);
    if (p == null) clips.put(id, p = MediaPlayer.create(context, id));
    if (p == null) return;
    p.setVolume(effectLevel * effectLevel, effectLevel * effectLevel);
    p.seekTo(0);
    p.start();
  }

  void music(boolean play) {
    if (music == null) return;
    if (play && musicLevel > 0) music.start();
    else if (music.isPlaying()) music.pause();
  }

  /** Persen 0..100. */
  void levels(int musicPercent, int effectPercent) {
    musicLevel = musicPercent / 100f;
    effectLevel = effectPercent / 100f;
    if (music != null) music.setVolume(musicLevel * musicLevel, musicLevel * musicLevel);
    if (effectLevel <= 0) silenceClips();
  }

  void silenceClips() {
    for (MediaPlayer p : clips.values()) if (p != null && p.isPlaying()) p.pause();
  }

  void release() {
    if (music != null) music.release();
    for (MediaPlayer p : clips.values()) if (p != null) p.release();
    for (AudioTrack t : effects.values()) t.release();
  }
}
