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
  private AudioTrack synth; // lagu buatan; null = lagu klasik dari berkas
  private int song;
  private boolean wanted;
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
    wanted = play;
    boolean on = play && musicLevel > 0;
    if (music != null) {
      if (on && song == 0) music.start();
      else if (music.isPlaying()) music.pause();
    }
    if (synth != null) {
      try {
        if (on) synth.play();
        else if (synth.getPlayState() == AudioTrack.PLAYSTATE_PLAYING) synth.pause();
      } catch (IllegalStateException lost) {
        synth = null;
      }
    }
  }

  /** 0 klasik (berkas), 1 tenang, 2 arcade, 3 zen, 4 epik. */
  void track(int index) {
    if (index == song) return;
    boolean playing = wanted;
    music(false);
    if (synth != null) synth.release();
    synth = null;
    song = index;
    if (index > 0) synth = compose(index);
    setSynthVolume();
    music(playing);
  }

  private void setSynthVolume() {
    if (synth != null) synth.setVolume(musicLevel * musicLevel);
  }

  /** Lagu pendek berulang yang disusun dari nada, tanpa berkas tambahan. */
  private static AudioTrack compose(int index) {
    float beat = index == 2 ? .16f : index == 4 ? .25f : index == 3 ? .7f : .42f;
    int steps = 32;
    float[] b = new float[(int) (beat * steps * RATE)];
    int[][] chords = index == 4 ? new int[][] {{45, 52, 57}, {41, 48, 53}, {43, 50, 55}, {40, 47, 52}}
        : index == 2 ? new int[][] {{48, 52, 55}, {45, 48, 52}, {41, 45, 48}, {43, 47, 50}}
        : new int[][] {{48, 55, 64}, {45, 52, 60}, {41, 48, 57}, {43, 50, 59}};
    int[] pentatonic = {72, 74, 76, 79, 81, 84};
    Random random = new Random(index * 31L);
    for (int i = 0; i < steps; i++) {
      int[] chord = chords[i / 8];
      float at = i * beat;
      if (index == 1) { // tenang: arpeggio lembut
        tone(b, hz(chord[i % 3] + 12), at, beat * 2.4f, 0, .22f, hz(chord[i % 3] + 12));
        if (i % 8 == 0) tone(b, hz(chord[0] - 12), at, beat * 7, 2, .22f, hz(chord[0] - 12));
      } else if (index == 2) { // arcade: melodi kotak lincah + bas
        int note = chord[(i * 5) % 3] + 24;
        tone(b, hz(note), at, beat * .9f, 1, .07f, hz(note));
        if (i % 2 == 0) tone(b, hz(chord[0] - 12), at, beat * 1.6f, 2, .24f, hz(chord[0] - 12));
        if (i % 4 == 2) noise(b, at, .05f, .8f, .18f);
      } else if (index == 3) { // zen: lonceng jarang
        if (random.nextInt(3) != 0) {
          int note = pentatonic[random.nextInt(pentatonic.length)];
          tone(b, hz(note), at, beat * 3, 0, .16f, hz(note));
        }
        if (i % 8 == 0) tone(b, hz(chord[0]), at, beat * 8, 0, .2f, hz(chord[0]));
      } else { // epik: derap genderang dan akor tegas
        tone(b, 110, at, .18f, 0, i % 4 == 0 ? .5f : .2f, 45);
        if (i % 4 == 0) for (int n : chord) tone(b, hz(n + 12), at, beat * 3.6f, 3, .07f, hz(n + 12));
        if (i % 2 == 1) tone(b, hz(chord[i % 3] + 24), at, beat * 1.2f, 2, .12f, hz(chord[i % 3] + 24));
      }
    }
    short[] pcm = new short[b.length];
    for (int i = 0; i < pcm.length; i++) pcm[i] = (short) (Math.max(-1, Math.min(1, b[i])) * 30000);
    try {
      AudioTrack t = new AudioTrack(
          new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME).build(),
          new AudioFormat.Builder().setSampleRate(RATE).setEncoding(AudioFormat.ENCODING_PCM_16BIT)
              .setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build(),
          pcm.length * 2, AudioTrack.MODE_STATIC, 0);
      t.write(pcm, 0, pcm.length);
      if (t.getState() != AudioTrack.STATE_INITIALIZED) {
        t.release();
        return null;
      }
      t.setLoopPoints(0, pcm.length, -1);
      return t;
    } catch (RuntimeException unavailable) {
      return null;
    }
  }

  private static float hz(int midi) {
    return (float) (440 * Math.pow(2, (midi - 69) / 12.0));
  }

  /** Persen 0..100. */
  void levels(int musicPercent, int effectPercent) {
    musicLevel = musicPercent / 100f;
    effectLevel = effectPercent / 100f;
    if (music != null) music.setVolume(musicLevel * musicLevel, musicLevel * musicLevel);
    setSynthVolume();
    if (effectLevel <= 0) silenceClips();
  }

  void silenceClips() {
    for (MediaPlayer p : clips.values()) if (p != null && p.isPlaying()) p.pause();
  }

  void release() {
    if (music != null) music.release();
    if (synth != null) synth.release();
    for (MediaPlayer p : clips.values()) if (p != null) p.release();
    for (AudioTrack t : effects.values()) t.release();
  }
}
