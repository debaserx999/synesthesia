#define GL_GLEXT_PROTOTYPES
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GL/gl.h>
#include <algorithm>
#include <chrono>
#include <fstream>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>
using namespace std;
int main(int argc, char **argv) {
  if (argc < 4 || argc > 5) {
    cerr << "Usage: egl shader.frag width height [bench]\n";
    return 2;
  }
  int w = atoi(argv[2]), h = atoi(argv[3]);
  if (w < 1 || h < 1 || w > 8192 || h > 8192)
    return 2;
  EGLDisplay d = eglGetPlatformDisplay(EGL_PLATFORM_SURFACELESS_MESA,
                                       EGL_DEFAULT_DISPLAY, nullptr);
  int major, minor;
  if (!eglInitialize(d, &major, &minor))
    return 1;
  eglBindAPI(EGL_OPENGL_API);
  int a[] = {EGL_SURFACE_TYPE,
             EGL_PBUFFER_BIT,
             EGL_RENDERABLE_TYPE,
             EGL_OPENGL_BIT,
             EGL_RED_SIZE,
             8,
             EGL_GREEN_SIZE,
             8,
             EGL_BLUE_SIZE,
             8,
             EGL_NONE};
  EGLConfig cf;
  int n;
  if (!eglChooseConfig(d, a, &cf, 1, &n) || n < 1)
    return 2;
  int sa[] = {EGL_WIDTH, w, EGL_HEIGHT, h, EGL_NONE};
  auto surf = eglCreatePbufferSurface(d, cf, sa);
  auto ctx = eglCreateContext(d, cf, EGL_NO_CONTEXT, nullptr);
  if (!eglMakeCurrent(d, surf, surf, ctx))
    return 2;
  cerr << glGetString(GL_RENDERER) << '\n';
  GLuint prog = glCreateProgram();
  auto shader = [&](int kind, string src) {
    auto s = glCreateShader(kind);
    auto p = src.c_str();
    glShaderSource(s, 1, &p, nullptr);
    glCompileShader(s);
    int ok;
    glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
    if (!ok) {
      char log[4096];
      glGetShaderInfoLog(s, 4096, nullptr, log);
      cerr << log;
      exit(3);
    }
    glAttachShader(prog, s);
  };
  shader(GL_VERTEX_SHADER, "#version 330 core\n void "
                           "main(){gl_Position=vec4(gl_VertexID==1?3.:-1.,gl_"
                           "VertexID==2?3.:-1.,0.,1.);}");
  string src, line;
  ifstream file(argv[1]);
  vector<string> names;
  if (!file)
    return 3;
  while (getline(file, line)) {
    if (line.find("#version") != string::npos)
      line = "#version 330 core";
    if (line.find("#include") != string::npos)
      line = "vec2 FlutterFragCoord(){return gl_FragCoord.xy;}";
    if (line.rfind("uniform float ", 0) == 0)
      names.push_back(line.substr(14, line.find(';') - 14));
    src += line + "\n";
  }
  shader(GL_FRAGMENT_SHADER, src);
  glLinkProgram(prog);
  int ok;
  glGetProgramiv(prog, GL_LINK_STATUS, &ok);
  if (!ok) {
    char log[4096];
    glGetProgramInfoLog(prog, 4096, nullptr, log);
    cerr << log;
    return 4;
  }
  GLuint vao;
  glGenVertexArrays(1, &vao);
  glBindVertexArray(vao);
  glUseProgram(prog);
  glUniform2f(glGetUniformLocation(prog, "uSize"), w, h);
  vector<unsigned char> pixels(w * h * 4);
  glViewport(0, 0, w, h);
  vector<int> locs;
  for (auto name : names) {
    locs.push_back(glGetUniformLocation(prog, name.c_str()));
    if (locs.back() < 0)
      cerr << "not set " << name << endl;
  }
  int i = 0;
  vector<double> times;
  double start = 0;
  using clk = chrono::steady_clock;
  while (getline(cin, line)) {
    istringstream ss(line);
    float v;
    if (!(ss >> v >> v))
      return 5;
    for (auto id : locs) {
      if (!(ss >> v)) {
        cerr << "uniform count mismatch " << i << '\n';
        return 5;
      }
      glUniform1f(id, v);
    }
    if (ss >> v)
      return 6;
    auto t0 = clk::now();
    glDrawArrays(GL_TRIANGLES, 0, 3);
    if (argc > 4) {
      glFinish();
      if (i > 4)
        times.push_back(
            chrono::duration<double, milli>(clk::now() - t0).count());
    } else {
      glReadPixels(0, 0, w, h, GL_RGBA, GL_UNSIGNED_BYTE, pixels.data());
      if (fwrite(pixels.data(), 1, pixels.size(), stdout) != pixels.size())
        return 7;
    }
    ++i;
  }
  if (!times.empty()) {
    sort(times.begin(), times.end());
    cerr << w << "x" << h << " p50 " << times[times.size() / 2] << " ms, p95 "
         << times[times.size() * 95 / 100] << " ms\n";
  }
  cerr << "frames=" << i << "\n";
  return glGetError() ? 8 : 0;
}
