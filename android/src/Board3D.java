package com.riyan.caturmaster;

import android.content.Context;
import android.opengl.GLES20;
import android.opengl.GLSurfaceView;
import android.opengl.Matrix;
import android.view.MotionEvent;
import android.view.ScaleGestureDetector;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.FloatBuffer;
import java.util.ArrayList;
import java.util.List;
import java.util.Random;
import java.util.function.IntConsumer;
import javax.microedition.khronos.egl.EGL10;
import javax.microedition.khronos.egl.EGLConfig;
import javax.microedition.khronos.egl.EGLDisplay;
import javax.microedition.khronos.opengles.GL10;

/** Papan catur 3D: geser untuk memutar kamera, cubit untuk zoom, ketuk untuk memilih. */
final class Board3D extends GLSurfaceView implements GLSurfaceView.Renderer {
  /** Keadaan yang digambar; dibuat baru tiap berubah supaya aman antar-thread. */
  static final class Scene {
    int[] board = new int[64];
    int selected = -1, lastFrom = -1, lastTo = -1, check = -1;
    List<Integer> targets = new ArrayList<>();
    int animFrom = -1, animTo = -1, animTaken, takenSquare = -1, rookFrom = -1, rookTo = -1;
    long start;
  }

  // petak terang, petak gelap, bingkai, latar atas, latar bawah
  static final int[][] THEMES = {
    {0xEED9B6, 0x8E5A3B, 0x4A2A17, 0x4C2A8A, 0x0D0A1F},
    {0xF2E8D0, 0x5E8A52, 0x2F4528, 0x1F6B45, 0x04160D},
    {0xDCE6EE, 0x4F7391, 0x22394D, 0x1678A8, 0x030B1A},
    {0xC9CCD6, 0x3B3F52, 0x14151D, 0x0E4F6E, 0x04050A},
    {0xF6DFE6, 0x9C4466, 0x4A1830, 0xA8326A, 0x16040E},
    {0xFFF1C1, 0xC0632B, 0x5A2308, 0xE8762C, 0x2B0A12},
    {0xD7F7F2, 0x138C86, 0x06403F, 0x0FA3B1, 0x021B26},
    {0xE9D8FF, 0x5B2A9E, 0x1D0B3F, 0xFF2E93, 0x0B0322},
  };

  static String themeName(int i) {
    String[] id = {"Galaksi", "Hutan", "Samudra", "Malam", "Mawar", "Senja", "Pirus", "Neon"};
    String[] en = {"Galaxy", "Forest", "Ocean", "Midnight", "Rose", "Sunset", "Teal", "Neon"};
    return (T.english ? en : id)[i];
  }
  private static final long ANIM_MS = 420;

  volatile Scene scene = new Scene();
  volatile int theme;
  private volatile long spinStart;
  private float[][] shown; // warna yang sedang tampil, mengejar warna tema
  volatile boolean menu = true;
  IntConsumer onSquare;

  private volatile float yaw, pitch = 50, zoom = 1, aspect = 0.5f;
  private final float[] view = new float[16], proj = new float[16], vp = new float[16], inverse = new float[16];
  private final float[] model = new float[16], mvp = new float[16], shadow = new float[16], tmp = new float[16];
  private final float[] eye = new float[3];
  private volatile float[] pickMatrix;
  private int width = 1, height = 1;

  private final int[][] pieces = new int[7][];
  private int[] cube, square, base, dot, ring, blob;
  private int program, bgProgram, aPos, aNormal, uMvp, uModel, uColor, uMode, uEye;
  private FloatBuffer screen;

  private final ArrayList<float[]> bits = new ArrayList<>(); // x y z vx vy vz lahir r g b
  private final Random random = new Random();
  private long lastFrame;

  private final ScaleGestureDetector pinch;
  private float downX, downY, lastX, lastY;
  private boolean dragging;

  Board3D(Context context) {
    super(context);
    setEGLContextClientVersion(2);
    setEGLConfigChooser(this::chooseConfig);
    setPreserveEGLContextOnPause(true);
    setRenderer(this);
    pinch = new ScaleGestureDetector(context, new ScaleGestureDetector.SimpleOnScaleGestureListener() {
      @Override
      public boolean onScale(ScaleGestureDetector d) {
        zoom = Math.max(0.65f, Math.min(1.6f, zoom / d.getScaleFactor()));
        return true;
      }
    });
  }

  private javax.microedition.khronos.egl.EGLConfig chooseConfig(EGL10 egl, EGLDisplay display) {
    for (int samples : new int[] {4, 2, 0}) {
      int[] want = {EGL10.EGL_RED_SIZE, 8, EGL10.EGL_GREEN_SIZE, 8, EGL10.EGL_BLUE_SIZE, 8, EGL10.EGL_DEPTH_SIZE, 16,
          EGL10.EGL_STENCIL_SIZE, 8, EGL10.EGL_RENDERABLE_TYPE, 4, EGL10.EGL_SAMPLE_BUFFERS, samples > 0 ? 1 : 0,
          EGL10.EGL_SAMPLES, samples, EGL10.EGL_NONE};
      EGLConfig[] out = new EGLConfig[1];
      int[] count = new int[1];
      if (egl.eglChooseConfig(display, want, out, 1, count) && count[0] > 0) return out[0];
    }
    throw new IllegalStateException("EGL config tidak tersedia");
  }

  void resetCamera(boolean blackSide) {
    yaw = blackSide ? 180 : 0;
    pitch = 50;
    zoom = 1;
  }

  /** Ganti tema dengan papan berputar sekali. */
  void applyTheme(int index) {
    theme = index;
    spinStart = System.currentTimeMillis();
    celebrate(-1, 40);
  }

  void topView() {
    pitch = 88;
  }

  void celebrate(int square, int count) {
    queueEvent(() -> spawn(square, count));
  }

  private void spawn(int square, int count) {
    float x = square < 0 ? 0 : square % 8 - 3.5f, z = square < 0 ? 0 : square / 8 - 3.5f;
    for (int i = 0; i < count; i++) {
      double a = random.nextDouble() * Math.PI * 2;
      float speed = 0.5f + random.nextFloat() * (square < 0 ? 4 : 2);
      float[] rgb = {random.nextFloat() * 0.6f + 0.4f, random.nextFloat() * 0.8f + 0.2f, random.nextFloat()};
      bits.add(new float[] {x, 0.6f, z, (float) Math.cos(a) * speed, 2 + random.nextFloat() * (square < 0 ? 7 : 3),
          (float) Math.sin(a) * speed, System.currentTimeMillis(), rgb[0], rgb[1], rgb[2]});
    }
  }

  // ---------- sentuhan ----------
  @Override
  public boolean onTouchEvent(MotionEvent e) {
    if (menu) return true;
    pinch.onTouchEvent(e);
    if (e.getPointerCount() > 1) dragging = true;
    float x = e.getX(), y = e.getY(), slop = 12 * getResources().getDisplayMetrics().density;
    switch (e.getActionMasked()) {
      case MotionEvent.ACTION_DOWN:
        downX = lastX = x;
        downY = lastY = y;
        dragging = false;
        break;
      case MotionEvent.ACTION_MOVE:
        if (Math.hypot(x - downX, y - downY) > slop) dragging = true;
        if (dragging && e.getPointerCount() == 1 && !pinch.isInProgress()) {
          yaw -= (x - lastX) * 0.25f;
          pitch = Math.max(22, Math.min(88, pitch + (y - lastY) * 0.18f));
        }
        lastX = x;
        lastY = y;
        break;
      case MotionEvent.ACTION_POINTER_UP:
        int other = e.getActionIndex() == 0 ? 1 : 0;
        lastX = e.getX(other);
        lastY = e.getY(other);
        break;
      case MotionEvent.ACTION_UP:
        if (!dragging) {
          int hit = pick(x, y);
          if (hit >= 0 && onSquare != null) onSquare.accept(hit);
        }
        break;
      default:
    }
    return true;
  }

  /** Sinar dari titik sentuh: kena badan bidak lebih dulu, kalau tidak, bidang papan. */
  private int pick(float x, float y) {
    float[] inv = pickMatrix;
    if (inv == null) return -1;
    float nx = 2 * x / getWidth() - 1, ny = 1 - 2 * y / getHeight();
    float[] near = new float[4], far = new float[4];
    Matrix.multiplyMV(near, 0, inv, 0, new float[] {nx, ny, -1, 1}, 0);
    Matrix.multiplyMV(far, 0, inv, 0, new float[] {nx, ny, 1, 1}, 0);
    float ox = near[0] / near[3], oy = near[1] / near[3], oz = near[2] / near[3];
    float dx = far[0] / far[3] - ox, dy = far[1] / far[3] - oy, dz = far[2] / far[3] - oz;
    Scene s = scene;
    int best = -1;
    float bestT = Float.MAX_VALUE;
    for (int i = 0; i < 64; i++) {
      if (s.board[i] == 0) continue;
      float cx = ox - (i % 8 - 3.5f), cz = oz - (i / 8 - 3.5f), r = 0.33f;
      float a = dx * dx + dz * dz, b = 2 * (cx * dx + cz * dz), c = cx * cx + cz * cz - r * r, disc = b * b - 4 * a * c;
      if (disc < 0 || a == 0) continue;
      float t = (float) ((-b - Math.sqrt(disc)) / (2 * a)), h = oy + t * dy;
      if (t > 0 && t < bestT && h >= 0 && h <= Meshes.HEIGHT[Math.abs(s.board[i])]) {
        bestT = t;
        best = i;
      }
    }
    if (best >= 0) return best;
    if (dy >= 0) return -1;
    float t = -oy / dy;
    int col = (int) Math.floor(ox + t * dx + 4), row = (int) Math.floor(oz + t * dz + 4);
    return col >= 0 && col < 8 && row >= 0 && row < 8 ? row * 8 + col : -1;
  }

  // ---------- OpenGL ----------
  private static int compile(String vertex, String fragment) {
    int p = GLES20.glCreateProgram();
    for (int i = 0; i < 2; i++) {
      int s = GLES20.glCreateShader(i == 0 ? GLES20.GL_VERTEX_SHADER : GLES20.GL_FRAGMENT_SHADER);
      GLES20.glShaderSource(s, i == 0 ? vertex : fragment);
      GLES20.glCompileShader(s);
      int[] ok = new int[1];
      GLES20.glGetShaderiv(s, GLES20.GL_COMPILE_STATUS, ok, 0);
      if (ok[0] == 0) throw new IllegalStateException(GLES20.glGetShaderInfoLog(s));
      GLES20.glAttachShader(p, s);
    }
    GLES20.glLinkProgram(p);
    return p;
  }

  private static FloatBuffer buffer(float[] data) {
    FloatBuffer b = ByteBuffer.allocateDirect(data.length * 4).order(ByteOrder.nativeOrder()).asFloatBuffer();
    b.put(data).position(0);
    return b;
  }

  private static int[] upload(float[] data) {
    int[] id = new int[1];
    GLES20.glGenBuffers(1, id, 0);
    GLES20.glBindBuffer(GLES20.GL_ARRAY_BUFFER, id[0]);
    GLES20.glBufferData(GLES20.GL_ARRAY_BUFFER, data.length * 4, buffer(data), GLES20.GL_STATIC_DRAW);
    GLES20.glBindBuffer(GLES20.GL_ARRAY_BUFFER, 0);
    return new int[] {id[0], data.length / 6};
  }

  @Override
  public void onSurfaceCreated(GL10 gl, EGLConfig config) {
    program = compile(
        "uniform mat4 uMvp, uModel; attribute vec3 aPos, aNormal; varying vec3 vPos, vNormal;"
            + "void main(){ vPos=(uModel*vec4(aPos,1.0)).xyz; vNormal=mat3(uModel[0].xyz,uModel[1].xyz,uModel[2].xyz)*aNormal;"
            + "gl_Position=uMvp*vec4(aPos,1.0); }",
        "precision mediump float; uniform vec4 uColor; uniform int uMode; uniform vec3 uEye; varying vec3 vPos, vNormal;"
            + "void main(){ if(uMode==1){ gl_FragColor=uColor; return; }"
            + "vec3 n=normalize(vNormal), e=normalize(uEye-vPos), l=normalize(vec3(0.35,1.0,0.25)), f=normalize(vec3(-0.7,0.35,-0.5));"
            + "if(dot(n,e)<0.0) n=-n; vec3 c=uColor.rgb;"
            // serat kayu/marmer prosedural
            + "if(uMode==2){ float g=sin(vPos.x*23.0+sin(vPos.z*5.0)*3.0+sin(vPos.x*3.0+vPos.z*11.0)*2.0); c*=0.96+0.05*g; }"
            + "float d=max(dot(n,l),0.0), s=pow(max(dot(n,normalize(l+e)),0.0),uMode==2?30.0:60.0);"
            + "float rim=pow(1.0-max(dot(n,e),0.0),3.0);"
            + "c=c*(0.34+0.72*d+0.22*max(dot(n,f),0.0))+vec3(s*(uMode==2?0.2:0.65))+vec3(0.35,0.4,0.6)*rim*(uMode==2?0.08:0.35);"
            + "gl_FragColor=vec4(c,uColor.a); }");
    bgProgram = compile(
        "attribute vec2 aPos; varying vec2 v; void main(){ v=aPos; gl_Position=vec4(aPos,0.999,1.0); }",
        "precision mediump float; uniform vec3 uTop, uBottom; uniform float uTime; varying vec2 v;"
            + "void main(){ vec3 c=mix(uBottom,uTop,smoothstep(-1.0,1.1,v.y));"
            + "c+=uTop*0.55*exp(-3.0*length(v-vec2(0.6*sin(uTime*0.23),0.55+0.15*cos(uTime*0.31))));"
            + "c+=uTop.brg*0.35*exp(-3.5*length(v-vec2(0.7*cos(uTime*0.17),-0.5)));"
            // bintang berkelip
            + "vec2 g=floor(v*vec2(38.0,76.0)); float h=fract(sin(dot(g,vec2(12.9898,78.233)))*43758.5453);"
            + "if(h>0.992) c+=vec3(0.6)*(0.5+0.5*sin(uTime*2.0+h*900.0))*smoothstep(0.45,0.05,length(fract(v*vec2(38.0,76.0))-0.5));"
            + "gl_FragColor=vec4(c,1.0); }");
    aPos = GLES20.glGetAttribLocation(program, "aPos");
    aNormal = GLES20.glGetAttribLocation(program, "aNormal");
    uMvp = GLES20.glGetUniformLocation(program, "uMvp");
    uModel = GLES20.glGetUniformLocation(program, "uModel");
    uColor = GLES20.glGetUniformLocation(program, "uColor");
    uMode = GLES20.glGetUniformLocation(program, "uMode");
    uEye = GLES20.glGetUniformLocation(program, "uEye");
    for (int t = 1; t <= 6; t++) pieces[t] = upload(Meshes.piece(t));
    cube = upload(Meshes.box(-.5f, -.5f, -.5f, .5f, .5f, .5f));
    square = upload(Meshes.box(-.5f, -.12f, -.5f, .5f, 0, .5f));
    base = upload(Meshes.box(-4.6f, -.62f, -4.6f, 4.6f, -.13f, 4.6f));
    dot = upload(Meshes.disc(0, .17f));
    ring = upload(Meshes.disc(.38f, .49f));
    blob = upload(Meshes.disc(0, .42f));
    screen = buffer(new float[] {-1, -1, 1, -1, -1, 1, 1, 1});
    // matriks bayangan: proyeksikan geometri ke bidang papan searah cahaya
    Matrix.setIdentityM(shadow, 0);
    shadow[4] = -0.35f;
    shadow[5] = 0;
    shadow[6] = -0.25f;
    shadow[13] = 0.006f;
  }

  @Override
  public void onSurfaceChanged(GL10 gl, int w, int h) {
    width = w;
    height = h;
    aspect = (float) w / h;
    GLES20.glViewport(0, 0, w, h);
  }

  @Override
  public void onDrawFrame(GL10 gl) {
    long now = System.currentTimeMillis();
    float dt = Math.min(0.05f, (now - lastFrame) / 1000f);
    lastFrame = now;
    float seconds = (now % 600000) / 1000f;
    int[] goal = THEMES[theme % THEMES.length];
    if (shown == null) {
      shown = new float[goal.length][3];
      for (int i = 0; i < goal.length; i++)
        for (int k = 0; k < 3; k++) shown[i][k] = goal[i] >> (16 - 8 * k) & 255;
    }
    int[] colors = new int[goal.length];
    for (int i = 0; i < goal.length; i++)
      for (int k = 0; k < 3; k++) {
        shown[i][k] += ((goal[i] >> (16 - 8 * k) & 255) - shown[i][k]) * Math.min(1, dt * 6);
        colors[i] |= Math.round(shown[i][k]) << (16 - 8 * k);
      }
    Scene s = scene;

    GLES20.glClearStencil(0);
    GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT | GLES20.GL_DEPTH_BUFFER_BIT | GLES20.GL_STENCIL_BUFFER_BIT);
    GLES20.glDisable(GLES20.GL_DEPTH_TEST);
    GLES20.glUseProgram(bgProgram);
    int p = GLES20.glGetAttribLocation(bgProgram, "aPos");
    uniform3(bgProgram, "uTop", colors[3]);
    uniform3(bgProgram, "uBottom", colors[4]);
    GLES20.glUniform1f(GLES20.glGetUniformLocation(bgProgram, "uTime"), seconds);
    GLES20.glEnableVertexAttribArray(p);
    GLES20.glVertexAttribPointer(p, 2, GLES20.GL_FLOAT, false, 0, screen);
    GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4);
    GLES20.glDisableVertexAttribArray(p);
    GLES20.glEnable(GLES20.GL_DEPTH_TEST);

    // kamera: jarak disesuaikan agar seluruh papan muat di layar potret
    double fov = 36, tan = Math.tan(Math.toRadians(fov / 2));
    float distance = (float) Math.max(5.1 / (tan * aspect), 5.6 / tan) * (menu ? 1.5f : zoom);
    float lookY = menu ? -4.4f : 0; // di menu papan digeser naik, menjauhi tombol
    float spin = Math.min(1, (now - spinStart) / 900f);
    double a = Math.toRadians((menu ? seconds * 9 : yaw) + 360 * spin * spin * (3 - 2 * spin)), b = Math.toRadians(menu ? 34 : pitch);
    eye[0] = (float) (distance * Math.cos(b) * Math.sin(a));
    eye[1] = (float) (distance * Math.sin(b));
    eye[2] = (float) (distance * Math.cos(b) * Math.cos(a));
    Matrix.setLookAtM(view, 0, eye[0], eye[1], eye[2], 0, lookY, 0, 0, 1, 0);
    Matrix.perspectiveM(proj, 0, (float) fov, aspect, 1, 100);
    Matrix.multiplyMM(vp, 0, proj, 0, view, 0);
    float[] inv = new float[16];
    Matrix.invertM(inv, 0, vp, 0);
    pickMatrix = inv;

    GLES20.glUseProgram(program);
    GLES20.glUniform3f(uEye, eye[0], eye[1], eye[2]);

    // papan
    identity();
    draw(base, colors[2], 1, 2);
    for (int i = 0; i < 64; i++) {
      int color = colors[(i / 8 + i % 8) % 2];
      if (i == s.lastFrom || i == s.lastTo) color = blend(color, 0x4F8CFF, 0.45f);
      if (i == s.selected) color = blend(color, 0xFFD21F, 0.75f);
      if (i == s.check) color = blend(color, 0xFF2222, 0.55f + 0.35f * (float) Math.sin(seconds * 9));
      place(i % 8 - 3.5f, 0, i / 8 - 3.5f);
      draw(square, color, 1, 2);
    }
    // hiasan emas di sudut bingkai
    for (int i = 0; i < 4; i++) {
      place(i % 2 == 0 ? -4.3f : 4.3f, -0.05f, i < 2 ? -4.3f : 4.3f);
      Matrix.scaleM(model, 0, .34f, .16f, .34f);
      draw(cube, 0xE0B04A, 1, 0);
    }

    float t = Math.min(1f, (now - s.start) / (float) ANIM_MS), ease = t * t * (3 - 2 * t);

    // bayangan bidak (stencil mencegah bayangan bertumpuk jadi makin gelap)
    GLES20.glEnable(GLES20.GL_BLEND);
    GLES20.glBlendFunc(GLES20.GL_SRC_ALPHA, GLES20.GL_ONE_MINUS_SRC_ALPHA);
    GLES20.glDepthMask(false);
    GLES20.glEnable(GLES20.GL_STENCIL_TEST);
    GLES20.glStencilFunc(GLES20.GL_EQUAL, 0, 0xFF);
    GLES20.glStencilOp(GLES20.GL_KEEP, GLES20.GL_KEEP, GLES20.GL_INCR);
    for (int i = 0; i < 64; i++) {
      if (s.board[i] == 0) continue;
      pieceMatrix(s, i, ease, seconds);
      Matrix.multiplyMM(tmp, 0, shadow, 0, model, 0);
      System.arraycopy(tmp, 0, model, 0, 16);
      draw(pieces[Math.abs(s.board[i])], 0x000000, 0.36f, 1);
    }
    GLES20.glDisable(GLES20.GL_STENCIL_TEST);
    // bayangan kontak di bawah tiap bidak
    for (int i = 0; i < 64; i++) {
      if (s.board[i] == 0 || (i == s.animTo && t < 1)) continue;
      place(i % 8 - 3.5f, 0.008f, i / 8 - 3.5f);
      draw(blob, 0x000000, 0.28f, 1);
    }
    // titik langkah sah dan cincin target makan
    for (int target : s.targets) {
      place(target % 8 - 3.5f, 0.02f, target / 8 - 3.5f);
      float pulse = 1 + 0.1f * (float) Math.sin(seconds * 6);
      Matrix.scaleM(model, 0, pulse, 1, pulse);
      boolean takes = s.board[target] != 0;
      draw(takes ? ring : dot, takes ? 0xFF3B30 : 0x22E06B, 0.85f, 1);
    }
    GLES20.glDepthMask(true);
    GLES20.glDisable(GLES20.GL_BLEND);

    for (int i = 0; i < 64; i++) {
      if (s.board[i] == 0) continue;
      pieceMatrix(s, i, ease, seconds);
      draw(pieces[Math.abs(s.board[i])], s.board[i] > 0 ? 0xE9D3A6 : 0x2E2A52, 1, 0);
    }
    // bidak yang dimakan: terpental, berputar, mengecil
    if (s.animTaken != 0 && t < 1) {
      int q = s.takenSquare;
      place(q % 8 - 3.5f + ease * 1.2f, 2.4f * ease, q / 8 - 3.5f);
      Matrix.rotateM(model, 0, 540 * ease, 1, 0.3f, 0.6f);
      Matrix.scaleM(model, 0, 1 - ease, 1 - ease, 1 - ease);
      draw(pieces[Math.abs(s.animTaken)], s.animTaken > 0 ? 0xE9D3A6 : 0x2E2A52, 1, 0);
    }
    // serpihan / konfeti
    for (int i = bits.size() - 1; i >= 0; i--) {
      float[] q = bits.get(i);
      float age = (now - q[6]) / 1000f;
      if (age > 1.8f) {
        bits.remove(i);
        continue;
      }
      q[4] -= 9 * dt;
      for (int k = 0; k < 3; k++) q[k] += q[k + 3] * dt;
      place(q[0], q[1], q[2]);
      Matrix.rotateM(model, 0, age * 600 + i * 20, 1, 1, 0);
      float size = 0.13f * (1 - age / 1.8f);
      Matrix.scaleM(model, 0, size, size, size);
      draw(cube, (int) (q[7] * 255) << 16 | (int) (q[8] * 255) << 8 | (int) (q[9] * 255), 1, 1);
    }
  }

  private void pieceMatrix(Scene s, int i, float ease, float seconds) {
    float x = i % 8 - 3.5f, z = i / 8 - 3.5f, y = 0;
    int type = Math.abs(s.board[i]);
    if (ease < 1 && (i == s.animTo || i == s.rookTo)) {
      int from = i == s.animTo ? s.animFrom : s.rookFrom;
      float fx = from % 8 - 3.5f, fz = from / 8 - 3.5f;
      x = fx + (x - fx) * ease;
      z = fz + (z - fz) * ease;
      y = (float) Math.sin(Math.PI * ease) * (type == Chess.N || i == s.rookTo ? 1.5f : 0.55f);
    } else if (i == s.selected) {
      y = 0.28f + 0.07f * (float) Math.sin(seconds * 5);
    }
    place(x, y, z);
    if (s.board[i] < 0) Matrix.rotateM(model, 0, 180, 0, 1, 0);
    if (type == Chess.N) Matrix.rotateM(model, 0, 62, 0, 1, 0); // serong supaya profil kuda terlihat
  }

  private void identity() {
    Matrix.setIdentityM(model, 0);
  }

  private void place(float x, float y, float z) {
    Matrix.setIdentityM(model, 0);
    Matrix.translateM(model, 0, x, y, z);
  }

  private void draw(int[] mesh, int rgb, float alpha, int mode) {
    Matrix.multiplyMM(mvp, 0, vp, 0, model, 0);
    GLES20.glUniformMatrix4fv(uMvp, 1, false, mvp, 0);
    GLES20.glUniformMatrix4fv(uModel, 1, false, model, 0);
    GLES20.glUniform4f(uColor, (rgb >> 16 & 255) / 255f, (rgb >> 8 & 255) / 255f, (rgb & 255) / 255f, alpha);
    GLES20.glUniform1i(uMode, mode);
    GLES20.glBindBuffer(GLES20.GL_ARRAY_BUFFER, mesh[0]);
    GLES20.glEnableVertexAttribArray(aPos);
    GLES20.glEnableVertexAttribArray(aNormal);
    GLES20.glVertexAttribPointer(aPos, 3, GLES20.GL_FLOAT, false, 24, 0);
    GLES20.glVertexAttribPointer(aNormal, 3, GLES20.GL_FLOAT, false, 24, 12);
    GLES20.glDrawArrays(GLES20.GL_TRIANGLES, 0, mesh[1]);
    GLES20.glDisableVertexAttribArray(aPos);
    GLES20.glDisableVertexAttribArray(aNormal);
    GLES20.glBindBuffer(GLES20.GL_ARRAY_BUFFER, 0);
  }

  private static void uniform3(int program, String name, int rgb) {
    GLES20.glUniform3f(GLES20.glGetUniformLocation(program, name), (rgb >> 16 & 255) / 255f, (rgb >> 8 & 255) / 255f, (rgb & 255) / 255f);
  }

  private static int blend(int a, int b, float t) {
    int out = 0;
    for (int shift = 0; shift <= 16; shift += 8)
      out |= (int) ((a >> shift & 255) * (1 - t) + (b >> shift & 255) * t) << shift;
    return out;
  }
}
