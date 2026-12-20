// Synesthesia mobile-shell background client.
//
// A wlr-layer-shell background surface rendered with GLES3. The actual
// simulation and audio analysis run in the companion `synesthesia-feed`
// process; this client only parses its lines and draws them:
//
//   F <uSize.x> <uSize.y> <uniforms...> <opacity> <backingOpacity>
//   B <opacity> <backingOpacity>
//   D
//
// It never takes input and never draws outside its own background layer.

#include <wayland-client.h>
#include <wayland-egl.h>
#include <EGL/egl.h>
#include <GLES3/gl3.h>

#include "layer-shell.h"

#include <algorithm>
#include <cerrno>
#include <cmath>
#include <csignal>
#include <cstdarg>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <fstream>
#include <poll.h>
#include <sstream>
#include <string>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#include <vector>

namespace {

volatile sig_atomic_t running = 1;

void on_signal(int) { running = 0; }

void logf(const char* format, ...) {
  va_list args;
  va_start(args, format);
  std::fprintf(stderr, "synesthesia-wallpaper: ");
  std::vfprintf(stderr, format, args);
  std::fprintf(stderr, "\n");
  va_end(args);
}

std::string executable_dir() {
  char buffer[4096];
  ssize_t length = readlink("/proc/self/exe", buffer, sizeof(buffer) - 1);
  if (length <= 0) return ".";
  buffer[length] = '\0';
  std::string path(buffer);
  size_t slash = path.rfind('/');
  return slash == std::string::npos ? "." : path.substr(0, slash);
}

bool file_exists(const std::string& path) {
  struct stat info {};
  return stat(path.c_str(), &info) == 0;
}

std::string read_file(const char* path, bool& ok) {
  std::ifstream input(path, std::ios::binary);
  if (!input) {
    ok = false;
    return {};
  }
  std::ostringstream out;
  out << input.rdbuf();
  ok = true;
  return out.str();
}

std::string preprocess_shader(const std::string& source) {
  std::string text = source;

  size_t version = text.find("#version");
  if (version != std::string::npos) {
    size_t end = text.find('\n', version);
    if (end == std::string::npos) end = text.size();
    text.replace(
        version, end - version,
        "#version 300 es\nprecision highp float;\nprecision highp int;");
  } else {
    text = "#version 300 es\nprecision highp float;\nprecision highp int;\n" +
           text;
  }

  size_t cursor = 0;
  while (true) {
    size_t include = text.find("#include", cursor);
    if (include == std::string::npos) break;
    size_t end = text.find('\n', include);
    if (end == std::string::npos) end = text.size();
    std::string line = text.substr(include, end - include);
    if (line.find("runtime_effect.glsl") != std::string::npos) {
      text.replace(
          include, line.size(),
          "#define FlutterFragCoord() vec2(gl_FragCoord.x, uSize.y - gl_FragCoord.y)");
    }
    cursor = end;
  }
  return text;
}

std::vector<std::string> parse_float_uniforms(const std::string& source) {
  std::vector<std::string> names;
  std::istringstream stream(source);
  std::string line;
  while (std::getline(stream, line)) {
    size_t start = line.find_first_not_of(" \t\r\n");
    if (start == std::string::npos) continue;
    std::istringstream words(line.substr(start));
    std::string keyword;
    std::string type;
    std::string name;
    words >> keyword >> type >> name;
    if (keyword != "uniform" || type != "float" || name.empty()) continue;
    while (!name.empty() &&
           (name.back() == ';' || name.back() == '\r' || name.back() == ',')) {
      name.pop_back();
    }
    if (!name.empty()) names.push_back(name);
  }
  return names;
}

GLuint compile_shader(GLenum type, const std::string& source,
                      const char* label) {
  GLuint shader = glCreateShader(type);
  const char* text = source.c_str();
  glShaderSource(shader, 1, &text, nullptr);
  glCompileShader(shader);
  GLint ok = 0;
  glGetShaderiv(shader, GL_COMPILE_STATUS, &ok);
  if (!ok) {
    GLint length = 0;
    glGetShaderiv(shader, GL_INFO_LOG_LENGTH, &length);
    std::string log(static_cast<size_t>(std::max(1, length)), '\0');
    glGetShaderInfoLog(shader, length, nullptr, log.data());
    logf("%s shader failed to compile:\n%s", label, log.c_str());
    glDeleteShader(shader);
    return 0;
  }
  return shader;
}

GLuint link_program(GLuint vertex, GLuint fragment, const char* label) {
  GLuint program = glCreateProgram();
  glAttachShader(program, vertex);
  glAttachShader(program, fragment);
  glLinkProgram(program);
  GLint ok = 0;
  glGetProgramiv(program, GL_LINK_STATUS, &ok);
  if (!ok) {
    GLint length = 0;
    glGetProgramiv(program, GL_INFO_LOG_LENGTH, &length);
    std::string log(static_cast<size_t>(std::max(1, length)), '\0');
    glGetProgramInfoLog(program, length, nullptr, log.data());
    logf("%s program failed to link:\n%s", label, log.c_str());
    glDeleteProgram(program);
    return 0;
  }
  return program;
}

struct Scene {
  enum Kind { Clear, Black, Frame } kind = Clear;
  std::vector<float> values;
  float opacity = 0.0f;
  float backing = 0.0f;
};

struct Client {
  wl_display* display = nullptr;
  wl_registry* registry = nullptr;
  wl_compositor* compositor = nullptr;
  zwlr_layer_shell_v1* layer_shell = nullptr;
  wl_output* output = nullptr;
  wl_surface* surface = nullptr;
  zwlr_layer_surface_v1* layer_surface = nullptr;

  wl_egl_window* egl_window = nullptr;
  EGLDisplay egl_display = EGL_NO_DISPLAY;
  EGLConfig egl_config = nullptr;
  EGLContext egl_context = EGL_NO_CONTEXT;
  EGLSurface egl_surface = EGL_NO_SURFACE;

  int win_w = 0;
  int win_h = 0;
  bool configured = false;
  bool can_render = true;
  bool dirty = true;
  wl_callback* frame_cb = nullptr;

  // Feed process.
  int feed_fd = -1;
  pid_t feed_pid = -1;
  std::string feed_buffer;
  bool feed_eof = false;
  uint64_t feed_lines = 0;

  // Shader.
  std::string shader_source;
  std::vector<std::string> uniform_names;
  std::vector<GLint> uniform_locations;
  GLint u_size_location = -1;
  GLint scene_scale_location = -1;
  GLuint scene_program = 0;
  GLint composite_scale_location = -1;
  GLint composite_opacity_location = -1;
  GLint composite_texture_location = -1;
  GLint black_scale_location = -1;
  GLint black_opacity_location = -1;
  GLuint black_program = 0;
  GLuint composite_program = 0;
  GLuint quad_vao = 0;
  GLuint quad_vbo = 0;

  // Offscreen render target.
  GLuint fbo = 0;
  GLuint fbo_texture = 0;
  int fbo_w = 0;
  int fbo_h = 0;
  Scene scene;

  std::string shader_path;
  std::string feed_path;
  bool logged_frame_mismatch = false;
};

// --- wl_output (version 1, all callbacks are no-ops) ------------------------

void output_geometry(void*, wl_output*, int32_t, int32_t, int32_t, int32_t,
                     int32_t, const char*, const char*, int32_t) {}
void output_mode(void*, wl_output*, uint32_t, int32_t, int32_t, int32_t) {}
void output_done(void*, wl_output*) {}
void output_scale(void*, wl_output*, int32_t) {}
void output_name(void*, wl_output*, const char*) {}
void output_description(void*, wl_output*, const char*) {}

const wl_output_listener kOutputListener = {
    output_geometry, output_mode,      output_done,
    output_scale,    output_name,      output_description,
};

// --- wl_registry ------------------------------------------------------------

void registry_global(void* data, wl_registry* registry, uint32_t name,
                     const char* interface, uint32_t version) {
  Client* client = static_cast<Client*>(data);
  if (std::strcmp(interface, wl_compositor_interface.name) == 0) {
    uint32_t bind_version = std::min<uint32_t>(version, 4);
    client->compositor = static_cast<wl_compositor*>(
        wl_registry_bind(registry, name, &wl_compositor_interface, bind_version));
  } else if (std::strcmp(interface, zwlr_layer_shell_v1_interface.name) == 0) {
    uint32_t bind_version = std::min<uint32_t>(version, 4);
    client->layer_shell = static_cast<zwlr_layer_shell_v1*>(wl_registry_bind(
        registry, name, &zwlr_layer_shell_v1_interface, bind_version));
  } else if (std::strcmp(interface, wl_output_interface.name) == 0 &&
             client->output == nullptr) {
    client->output = static_cast<wl_output*>(
        wl_registry_bind(registry, name, &wl_output_interface, 1));
    wl_output_add_listener(client->output, &kOutputListener, nullptr);
  }
}

void registry_global_remove(void*, wl_registry*, uint32_t) {}

const wl_registry_listener kRegistryListener = {
    registry_global,
    registry_global_remove,
};

// --- layer surface ----------------------------------------------------------

void on_configure(Client* client, uint32_t width, uint32_t height) {
  if (width == 0 || height == 0) {
    logf("ignoring empty configure %ux%u", width, height);
    return;
  }
  client->win_w = static_cast<int>(width);
  client->win_h = static_cast<int>(height);
  if (client->egl_window == nullptr) {
    client->egl_window =
        wl_egl_window_create(client->surface, client->win_w, client->win_h);
    if (client->egl_window == nullptr) {
      logf("failed to create EGL window");
      running = 0;
      return;
    }

    client->egl_display = eglGetDisplay(
        reinterpret_cast<EGLNativeDisplayType>(client->display));
    EGLint major = 0;
    EGLint minor = 0;
    if (client->egl_display == EGL_NO_DISPLAY ||
        !eglInitialize(client->egl_display, &major, &minor)) {
      logf("eglInitialize failed");
      running = 0;
      return;
    }
    if (!eglBindAPI(EGL_OPENGL_ES_API)) {
      logf("eglBindAPI failed");
      running = 0;
      return;
    }

    const EGLint config_attributes[] = {
        EGL_SURFACE_TYPE,    EGL_WINDOW_BIT,
        EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT,
        EGL_RED_SIZE,        8,
        EGL_GREEN_SIZE,      8,
        EGL_BLUE_SIZE,       8,
        EGL_ALPHA_SIZE,      8,
        EGL_DEPTH_SIZE,      0,
        EGL_STENCIL_SIZE,    0,
        EGL_NONE,
    };
    EGLint config_count = 0;
    if (!eglChooseConfig(client->egl_display, config_attributes,
                         &client->egl_config, 1, &config_count) ||
        config_count < 1) {
      logf("no matching EGL config");
      running = 0;
      return;
    }

    const EGLint context_attributes[] = {
        EGL_CONTEXT_CLIENT_VERSION,
        3,
        EGL_NONE,
    };
    client->egl_context = eglCreateContext(
        client->egl_display, client->egl_config, EGL_NO_CONTEXT,
        context_attributes);
    if (client->egl_context == EGL_NO_CONTEXT) {
      logf("eglCreateContext failed");
      running = 0;
      return;
    }
    client->egl_surface = eglCreateWindowSurface(
        client->egl_display, client->egl_config,
        reinterpret_cast<EGLNativeWindowType>(client->egl_window), nullptr);
    if (client->egl_surface == EGL_NO_SURFACE) {
      logf("eglCreateWindowSurface failed");
      running = 0;
      return;
    }
    if (!eglMakeCurrent(client->egl_display, client->egl_surface,
                        client->egl_surface, client->egl_context)) {
      logf("eglMakeCurrent failed");
      running = 0;
      return;
    }
    eglSwapInterval(client->egl_display, 0);

    logf("EGL %d.%d, %s, GL %s", major, minor,
         eglQueryString(client->egl_display, EGL_EXTENSIONS) ? "extensions ok"
                                                             : "no extensions",
         reinterpret_cast<const char*>(glGetString(GL_VERSION)));
    client->configured = true;
    client->can_render = true;
    client->dirty = true;
  } else {
    wl_egl_window_resize(client->egl_window, client->win_w, client->win_h, 0,
                         0);
    client->dirty = true;
  }
  logf("configured %dx%d", client->win_w, client->win_h);
}

void layer_surface_configure(void* data, zwlr_layer_surface_v1* surface,
                             uint32_t serial, uint32_t width, uint32_t height) {
  Client* client = static_cast<Client*>(data);
  zwlr_layer_surface_v1_ack_configure(surface, serial);
  on_configure(client, width, height);
}

void layer_surface_closed(void*, zwlr_layer_surface_v1*) {
  logf("layer surface closed by compositor");
  running = 0;
}

const zwlr_layer_surface_v1_listener kLayerSurfaceListener = {
    layer_surface_configure,
    layer_surface_closed,
};

void frame_done(void* data, wl_callback* callback, uint32_t) {
  Client* client = static_cast<Client*>(data);
  if (client->frame_cb == callback) client->frame_cb = nullptr;
  wl_callback_destroy(callback);
  client->can_render = true;
}

const wl_callback_listener kFrameListener = {frame_done};

// --- GL helpers -------------------------------------------------------------

bool ensure_fbo(Client* client, int width, int height) {
  if (client->fbo != 0 && client->fbo_w == width && client->fbo_h == height) {
    return true;
  }
  if (client->fbo != 0) {
    glDeleteFramebuffers(1, &client->fbo);
    client->fbo = 0;
  }
  if (client->fbo_texture != 0) {
    glDeleteTextures(1, &client->fbo_texture);
    client->fbo_texture = 0;
  }
  glGenTextures(1, &client->fbo_texture);
  glBindTexture(GL_TEXTURE_2D, client->fbo_texture);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
  glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, width, height, 0, GL_RGBA,
               GL_UNSIGNED_BYTE, nullptr);
  glGenFramebuffers(1, &client->fbo);
  glBindFramebuffer(GL_FRAMEBUFFER, client->fbo);
  glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D,
                         client->fbo_texture, 0);
  GLenum status = glCheckFramebufferStatus(GL_FRAMEBUFFER);
  glBindFramebuffer(GL_FRAMEBUFFER, 0);
  if (status != GL_FRAMEBUFFER_COMPLETE) {
    logf("framebuffer incomplete: 0x%x", status);
    glDeleteFramebuffers(1, &client->fbo);
    glDeleteTextures(1, &client->fbo_texture);
    client->fbo = 0;
    client->fbo_texture = 0;
    return false;
  }
  client->fbo_w = width;
  client->fbo_h = height;
  return true;
}

bool init_gl(Client* client) {
  const std::string vertex_source = R"GLSL(#version 300 es
layout(location = 0) in vec2 aPos;
layout(location = 1) in vec2 aUv;
uniform vec2 uScale;
out vec2 vUv;
void main() {
  gl_Position = vec4(aPos * uScale, 0.0, 1.0);
  vUv = aUv;
}
)GLSL";

  const std::string composite_fragment_source = R"GLSL(#version 300 es
precision highp float;
in vec2 vUv;
uniform sampler2D uTexture;
uniform float uOpacity;
out vec4 outColor;
void main() {
  vec4 t = texture(uTexture, vUv);
  outColor = vec4(t.rgb * t.a, t.a) * uOpacity;
}
)GLSL";

  const std::string black_fragment_source = R"GLSL(#version 300 es
precision highp float;
uniform float uOpacity;
out vec4 outColor;
void main() {
  outColor = vec4(0.0, 0.0, 0.0, uOpacity);
}
)GLSL";

  const std::string scene_source = preprocess_shader(client->shader_source);
  client->uniform_names = parse_float_uniforms(scene_source);
  logf("shader uniforms: %zu float + uSize", client->uniform_names.size());

  GLuint vertex = compile_shader(GL_VERTEX_SHADER, vertex_source, "vertex");
  GLuint scene_fragment =
      compile_shader(GL_FRAGMENT_SHADER, scene_source, "scene");
  GLuint composite_fragment = compile_shader(
      GL_FRAGMENT_SHADER, composite_fragment_source, "composite");
  GLuint black_fragment =
      compile_shader(GL_FRAGMENT_SHADER, black_fragment_source, "black");
  if (!vertex || !scene_fragment || !composite_fragment || !black_fragment) {
    if (vertex) glDeleteShader(vertex);
    if (scene_fragment) glDeleteShader(scene_fragment);
    if (composite_fragment) glDeleteShader(composite_fragment);
    if (black_fragment) glDeleteShader(black_fragment);
    return false;
  }

  client->scene_program = link_program(vertex, scene_fragment, "scene");
  client->composite_program =
      link_program(vertex, composite_fragment, "composite");
  client->black_program = link_program(vertex, black_fragment, "black");
  glDeleteShader(vertex);
  glDeleteShader(scene_fragment);
  glDeleteShader(composite_fragment);
  glDeleteShader(black_fragment);
  if (!client->scene_program || !client->composite_program ||
      !client->black_program) {
    return false;
  }

  client->u_size_location =
      glGetUniformLocation(client->scene_program, "uSize");
  client->scene_scale_location =
      glGetUniformLocation(client->scene_program, "uScale");
  client->uniform_locations.reserve(client->uniform_names.size());
  for (const auto& name : client->uniform_names) {
    client->uniform_locations.push_back(
        glGetUniformLocation(client->scene_program, name.c_str()));
  }
  client->composite_scale_location =
      glGetUniformLocation(client->composite_program, "uScale");
  client->composite_opacity_location =
      glGetUniformLocation(client->composite_program, "uOpacity");
  client->composite_texture_location =
      glGetUniformLocation(client->composite_program, "uTexture");
  client->black_scale_location =
      glGetUniformLocation(client->black_program, "uScale");
  client->black_opacity_location =
      glGetUniformLocation(client->black_program, "uOpacity");

  const float vertices[] = {
      -1.0f, -1.0f, 0.0f, 0.0f, 1.0f, -1.0f, 1.0f, 0.0f,
      -1.0f, 1.0f,  0.0f, 1.0f, 1.0f, 1.0f,  1.0f, 1.0f,
  };
  glGenVertexArrays(1, &client->quad_vao);
  glBindVertexArray(client->quad_vao);
  glGenBuffers(1, &client->quad_vbo);
  glBindBuffer(GL_ARRAY_BUFFER, client->quad_vbo);
  glBufferData(GL_ARRAY_BUFFER, sizeof(vertices), vertices, GL_STATIC_DRAW);
  glEnableVertexAttribArray(0);
  glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 4 * sizeof(float),
                        static_cast<void*>(nullptr));
  glEnableVertexAttribArray(1);
  glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, 4 * sizeof(float),
                        reinterpret_cast<void*>(2 * sizeof(float)));
  glBindVertexArray(0);
  return true;
}

void draw(Client* client) {
  if (!client->configured || client->egl_surface == EGL_NO_SURFACE ||
      client->win_w <= 0 || client->win_h <= 0) {
    return;
  }
  if (!eglMakeCurrent(client->egl_display, client->egl_surface,
                      client->egl_surface, client->egl_context)) {
    logf("eglMakeCurrent failed while drawing");
    return;
  }

  const Scene& scene = client->scene;
  if (scene.kind == Scene::Frame &&
      scene.values.size() != client->uniform_names.size() + 2) {
    if (!client->logged_frame_mismatch) {
      client->logged_frame_mismatch = true;
      logf("feed scene has %zu values, shader expects %zu",
           scene.values.size(), client->uniform_names.size() + 2);
    }
  }

  int frame_w = 0;
  int frame_h = 0;
  bool have_frame = false;
  if (scene.kind == Scene::Frame &&
      scene.values.size() == client->uniform_names.size() + 2) {
    frame_w = static_cast<int>(std::lround(scene.values[0]));
    frame_h = static_cast<int>(std::lround(scene.values[1]));
    have_frame = frame_w > 0 && frame_h > 0 && frame_w <= 8192 &&
                 frame_h <= 8192 && ensure_fbo(client, frame_w, frame_h);
  }

  glBindFramebuffer(GL_FRAMEBUFFER, 0);
  glViewport(0, 0, client->win_w, client->win_h);
  glClearColor(0.0f, 0.0f, 0.0f, 0.0f);
  glClear(GL_COLOR_BUFFER_BIT);
  glDisable(GL_DEPTH_TEST);

  if (have_frame) {
    glBindFramebuffer(GL_FRAMEBUFFER, client->fbo);
    glViewport(0, 0, frame_w, frame_h);
    glDisable(GL_BLEND);
    glUseProgram(client->scene_program);
    if (client->scene_scale_location >= 0) {
      glUniform2f(client->scene_scale_location, 1.0f, 1.0f);
    }
    if (client->u_size_location >= 0) {
      glUniform2f(client->u_size_location, static_cast<float>(frame_w),
                  static_cast<float>(frame_h));
    }
    for (size_t i = 0; i < client->uniform_locations.size(); ++i) {
      if (client->uniform_locations[i] >= 0) {
        glUniform1f(client->uniform_locations[i],
                    scene.values[2 + i]);
      }
    }
    glBindVertexArray(client->quad_vao);
    glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
    glBindFramebuffer(GL_FRAMEBUFFER, 0);
    glViewport(0, 0, client->win_w, client->win_h);
  }

  glEnable(GL_BLEND);
  glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);

  const float backing = std::clamp(
      scene.kind == Scene::Frame ? scene.backing
                                 : (scene.kind == Scene::Black ? scene.backing : 0.0f),
      0.0f, 1.0f);
  if (backing > 0.0f) {
    glUseProgram(client->black_program);
    if (client->black_scale_location >= 0) {
      glUniform2f(client->black_scale_location, 1.0f, 1.0f);
    }
    if (client->black_opacity_location >= 0) {
      glUniform1f(client->black_opacity_location, backing);
    }
    glBindVertexArray(client->quad_vao);
    glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
  }

  if (have_frame && scene.opacity > 0.0f) {
    const float screen_aspect =
        static_cast<float>(client->win_w) / static_cast<float>(client->win_h);
    const float frame_aspect =
        static_cast<float>(frame_w) / static_cast<float>(frame_h);
    float scale_x = 1.0f;
    float scale_y = 1.0f;
    if (frame_aspect > screen_aspect) {
      scale_x = frame_aspect / screen_aspect;
    } else {
      scale_y = screen_aspect / frame_aspect;
    }

    glUseProgram(client->composite_program);
    if (client->composite_scale_location >= 0) {
      glUniform2f(client->composite_scale_location, scale_x, scale_y);
    }
    if (client->composite_opacity_location >= 0) {
      glUniform1f(client->composite_opacity_location,
                  std::clamp(scene.opacity, 0.0f, 1.0f));
    }
    if (client->composite_texture_location >= 0) {
      glUniform1i(client->composite_texture_location, 0);
    }
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, client->fbo_texture);
    glBindVertexArray(client->quad_vao);
    glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
  }

  glDisable(GL_BLEND);
  glBindVertexArray(0);

  if (client->frame_cb != nullptr) {
    wl_callback_destroy(client->frame_cb);
    client->frame_cb = nullptr;
  }
  client->frame_cb = wl_surface_frame(client->surface);
  wl_callback_add_listener(client->frame_cb, &kFrameListener, client);

  if (!eglSwapBuffers(client->egl_display, client->egl_surface)) {
    logf("eglSwapBuffers failed: 0x%x", eglGetError());
  }
  client->can_render = false;
  client->dirty = false;
}

// --- feed process -----------------------------------------------------------

void handle_feed_line(Client* client, const std::string& line) {
  if (line.empty()) return;
  const char type = line[0];
  const char* cursor = line.c_str() + 1;

  auto next_float = [&cursor](float& out) -> bool {
    while (*cursor == ' ' || *cursor == '\t' || *cursor == '\r') ++cursor;
    if (*cursor == '\0') return false;
    char* end = nullptr;
    errno = 0;
    float value = std::strtof(cursor, &end);
    if (end == cursor || errno == ERANGE || !std::isfinite(value)) {
      return false;
    }
    cursor = end;
    out = value;
    return true;
  };

  if (type == 'F') {
    const size_t expected = client->uniform_names.size() + 4;
    std::vector<float> values;
    values.reserve(expected);
    for (size_t i = 0; i < expected; ++i) {
      float value = 0.0f;
      if (!next_float(value)) return;
      values.push_back(value);
    }
    Scene next;
    next.kind = Scene::Frame;
    next.values.assign(values.begin(),
                       values.begin() + client->uniform_names.size() + 2);
    next.opacity = values[client->uniform_names.size() + 2];
    next.backing = values[client->uniform_names.size() + 3];
    client->scene = std::move(next);
    client->dirty = true;
  } else if (type == 'B') {
    float opacity = 0.0f;
    float backing = 0.0f;
    if (!next_float(opacity) || !next_float(backing)) return;
    (void)opacity;
    client->scene.kind = Scene::Black;
    client->scene.values.clear();
    client->scene.opacity = 0.0f;
    client->scene.backing = backing;
    client->dirty = true;
  } else if (type == 'D') {
    client->scene.kind = Scene::Clear;
    client->scene.values.clear();
    client->scene.opacity = 0.0f;
    client->scene.backing = 0.0f;
    client->dirty = true;
  }
}

void read_feed(Client* client) {
  if (client->feed_fd < 0) return;
  char buffer[8192];
  while (true) {
    ssize_t count = read(client->feed_fd, buffer, sizeof(buffer));
    if (count > 0) {
      client->feed_buffer.append(buffer, static_cast<size_t>(count));
    } else if (count == 0) {
      client->feed_eof = true;
      close(client->feed_fd);
      client->feed_fd = -1;
      logf("feed closed stdout; keeping the last frame");
      break;
    } else {
      if (errno == EINTR) continue;
      if (errno == EAGAIN || errno == EWOULDBLOCK) break;
      logf("feed read failed: %s", std::strerror(errno));
      close(client->feed_fd);
      client->feed_fd = -1;
      break;
    }
  }

  size_t start = 0;
  while (true) {
    size_t newline = client->feed_buffer.find('\n', start);
    if (newline == std::string::npos) break;
    handle_feed_line(client,
                     client->feed_buffer.substr(start, newline - start));
    ++client->feed_lines;
    start = newline + 1;
  }
  if (start > 0) client->feed_buffer.erase(0, start);
  if (client->feed_buffer.size() > (1u << 20)) {
    client->feed_buffer.clear();
    logf("dropping oversized feed line");
  }
}

void spawn_feed(Client* client) {
  int pipe_fds[2];
  if (pipe(pipe_fds) != 0) {
    logf("pipe failed: %s", std::strerror(errno));
    return;
  }
  pid_t pid = fork();
  if (pid < 0) {
    logf("fork failed: %s", std::strerror(errno));
    close(pipe_fds[0]);
    close(pipe_fds[1]);
    return;
  }
  if (pid == 0) {
    close(pipe_fds[0]);
    if (dup2(pipe_fds[1], STDOUT_FILENO) < 0) _exit(127);
    if (pipe_fds[1] != STDOUT_FILENO) close(pipe_fds[1]);
    for (int fd = 3; fd < 1024; ++fd) close(fd);
    execl(client->feed_path.c_str(), client->feed_path.c_str(),
          static_cast<char*>(nullptr));
    std::fprintf(stderr, "synesthesia-wallpaper: cannot exec %s: %s\n",
                 client->feed_path.c_str(), std::strerror(errno));
    _exit(127);
  }
  close(pipe_fds[1]);
  client->feed_pid = pid;
  client->feed_fd = pipe_fds[0];
  int flags = fcntl(client->feed_fd, F_GETFL, 0);
  if (flags >= 0) fcntl(client->feed_fd, F_SETFL, flags | O_NONBLOCK);
  logf("started feed %s", client->feed_path.c_str());
}

void stop_feed(Client* client) {
  if (client->feed_fd >= 0) {
    close(client->feed_fd);
    client->feed_fd = -1;
  }
  if (client->feed_pid > 0) {
    kill(client->feed_pid, SIGTERM);
    int status = 0;
    for (int attempt = 0; attempt < 20; ++attempt) {
      pid_t done = waitpid(client->feed_pid, &status, WNOHANG);
      if (done == client->feed_pid || (done < 0 && errno == ECHILD)) {
        client->feed_pid = -1;
        return;
      }
      usleep(10000);
    }
    kill(client->feed_pid, SIGKILL);
    waitpid(client->feed_pid, &status, 0);
    client->feed_pid = -1;
  }
}

// --- Wayland setup and loop -------------------------------------------------

bool connect_wayland(Client* client) {
  client->display = wl_display_connect(nullptr);
  if (client->display == nullptr) {
    logf("cannot connect to Wayland display");
    return false;
  }
  client->registry = wl_display_get_registry(client->display);
  if (client->registry == nullptr) return false;
  wl_registry_add_listener(client->registry, &kRegistryListener, client);
  if (wl_display_roundtrip(client->display) < 0) {
    logf("initial Wayland roundtrip failed");
    return false;
  }
  if (client->compositor == nullptr || client->layer_shell == nullptr) {
    logf("compositor has no wlr-layer-shell support");
    return false;
  }
  return true;
}

bool create_surface(Client* client) {
  if (client->output == nullptr) {
    logf("no Wayland output found");
    return false;
  }
  client->surface =
      wl_compositor_create_surface(client->compositor);
  if (client->surface == nullptr) return false;
  client->layer_surface = zwlr_layer_shell_v1_get_layer_surface(
      client->layer_shell, client->surface, client->output,
      ZWLR_LAYER_SHELL_V1_LAYER_BACKGROUND, "synesthesia");
  if (client->layer_surface == nullptr) return false;
  zwlr_layer_surface_v1_add_listener(client->layer_surface,
                                     &kLayerSurfaceListener, client);
  zwlr_layer_surface_v1_set_size(client->layer_surface, 0, 0);
  zwlr_layer_surface_v1_set_anchor(
      client->layer_surface,
      ZWLR_LAYER_SURFACE_V1_ANCHOR_TOP |
          ZWLR_LAYER_SURFACE_V1_ANCHOR_BOTTOM |
          ZWLR_LAYER_SURFACE_V1_ANCHOR_LEFT |
          ZWLR_LAYER_SURFACE_V1_ANCHOR_RIGHT);
  zwlr_layer_surface_v1_set_exclusive_zone(client->layer_surface, -1);
  zwlr_layer_surface_v1_set_keyboard_interactivity(
      client->layer_surface,
      ZWLR_LAYER_SURFACE_V1_KEYBOARD_INTERACTIVITY_NONE);
  wl_region* empty = wl_compositor_create_region(client->compositor);
  wl_surface_set_input_region(client->surface, empty);
  wl_region_destroy(empty);
  wl_surface_commit(client->surface);
  return true;
}

void main_loop(Client* client) {
  while (running) {
    while (wl_display_prepare_read(client->display) != 0) {
      if (wl_display_dispatch_pending(client->display) < 0) {
        running = 0;
        break;
      }
    }
    if (!running) break;
    if (wl_display_flush(client->display) < 0 && errno != EAGAIN) {
      logf("Wayland flush failed: %s", std::strerror(errno));
      break;
    }

    if (client->configured && client->can_render && client->dirty) {
      draw(client);
      if (wl_display_flush(client->display) < 0 && errno != EAGAIN) {
        logf("Wayland flush failed after drawing: %s", std::strerror(errno));
        break;
      }
    }

    struct pollfd descriptors[2];
    int count = 0;
    descriptors[count].fd = wl_display_get_fd(client->display);
    descriptors[count].events = POLLIN;
    descriptors[count].revents = 0;
    ++count;
    if (client->feed_fd >= 0) {
      descriptors[count].fd = client->feed_fd;
      descriptors[count].events = POLLIN;
      descriptors[count].revents = 0;
      ++count;
    }

    int ready = poll(descriptors, count, -1);
    if (ready < 0) {
      wl_display_cancel_read(client->display);
      if (errno == EINTR) continue;
      logf("poll failed: %s", std::strerror(errno));
      break;
    }

    if (descriptors[0].revents & POLLIN) {
      if (wl_display_read_events(client->display) < 0) {
        logf("Wayland read failed: %s", std::strerror(errno));
        break;
      }
      if (wl_display_dispatch_pending(client->display) < 0) {
        logf("Wayland dispatch failed: %s", std::strerror(errno));
        break;
      }
    } else {
      wl_display_cancel_read(client->display);
      if (descriptors[0].revents & (POLLERR | POLLHUP)) {
        logf("Wayland connection closed");
        break;
      }
    }

    if (count > 1 &&
        (descriptors[1].revents & (POLLIN | POLLHUP | POLLERR))) {
      read_feed(client);
    }
  }
}

void cleanup(Client* client) {
  stop_feed(client);
  if (client->frame_cb != nullptr) {
    wl_callback_destroy(client->frame_cb);
    client->frame_cb = nullptr;
  }
  if (client->egl_context != EGL_NO_CONTEXT) {
    eglMakeCurrent(client->egl_display, EGL_NO_SURFACE, EGL_NO_SURFACE,
                   EGL_NO_CONTEXT);
  }
  if (client->fbo != 0) glDeleteFramebuffers(1, &client->fbo);
  if (client->fbo_texture != 0) glDeleteTextures(1, &client->fbo_texture);
  if (client->quad_vbo != 0) glDeleteBuffers(1, &client->quad_vbo);
  if (client->quad_vao != 0) glDeleteVertexArrays(1, &client->quad_vao);
  if (client->scene_program != 0) glDeleteProgram(client->scene_program);
  if (client->composite_program != 0) {
    glDeleteProgram(client->composite_program);
  }
  if (client->black_program != 0) glDeleteProgram(client->black_program);
  if (client->egl_display != EGL_NO_DISPLAY) {
    if (client->egl_surface != EGL_NO_SURFACE) {
      eglDestroySurface(client->egl_display, client->egl_surface);
    }
    if (client->egl_context != EGL_NO_CONTEXT) {
      eglDestroyContext(client->egl_display, client->egl_context);
    }
  }
  if (client->egl_window != nullptr) wl_egl_window_destroy(client->egl_window);
  if (client->layer_surface != nullptr) {
    zwlr_layer_surface_v1_destroy(client->layer_surface);
  }
  if (client->surface != nullptr) wl_surface_destroy(client->surface);
  if (client->output != nullptr) wl_output_destroy(client->output);
  if (client->layer_shell != nullptr) {
    zwlr_layer_shell_v1_destroy(client->layer_shell);
  }
  if (client->compositor != nullptr) wl_compositor_destroy(client->compositor);
  if (client->registry != nullptr) wl_registry_destroy(client->registry);
  if (client->display != nullptr) wl_display_disconnect(client->display);
  if (client->egl_display != EGL_NO_DISPLAY) eglTerminate(client->egl_display);
}

bool load_shader(Client* client) {
  bool ok = false;
  client->shader_source = read_file(client->shader_path.c_str(), ok);
  if (!ok) {
    logf("cannot read shader %s", client->shader_path.c_str());
    return false;
  }
  return true;
}

void usage(const char* program) {
  std::fprintf(stderr,
               "usage: %s [--shader PATH] [--feed PATH]\n"
               "  shader defaults to $SYNESTHESIA_SHADER or "
               "/usr/local/share/synesthesia/continuum.frag\n"
               "  feed defaults to the sibling synesthesia-feed executable\n",
               program);
}

}  // namespace

int main(int argc, char** argv) {
  Client client;

  std::string shader_path;
  if (const char* env = std::getenv("SYNESTHESIA_SHADER")) {
    shader_path = env;
  } else {
    const std::string installed =
        "/usr/local/share/synesthesia/continuum.frag";
    shader_path = file_exists(installed)
                      ? installed
                      : executable_dir() + "/shaders/continuum.frag";
  }
  client.feed_path = executable_dir() + "/synesthesia-feed";
  if (!file_exists(client.feed_path)) {
    if (file_exists("/usr/local/bin/synesthesia-feed")) {
      client.feed_path = "/usr/local/bin/synesthesia-feed";
    } else {
      client.feed_path = "synesthesia-feed";
    }
  }

  for (int i = 1; i < argc; ++i) {
    const std::string argument = argv[i];
    if (argument == "--shader" || argument == "-s") {
      if (i + 1 >= argc) {
        usage(argv[0]);
        return 2;
      }
      shader_path = argv[++i];
    } else if (argument == "--feed" || argument == "-f") {
      if (i + 1 >= argc) {
        usage(argv[0]);
        return 2;
      }
      client.feed_path = argv[++i];
    } else if (argument == "--help" || argument == "-h") {
      usage(argv[0]);
      return 0;
    } else {
      usage(argv[0]);
      return 2;
    }
  }
  client.shader_path = shader_path;
  logf("shader %s", client.shader_path.c_str());

  std::signal(SIGPIPE, SIG_IGN);
  std::signal(SIGINT, on_signal);
  std::signal(SIGTERM, on_signal);
  std::signal(SIGHUP, on_signal);

  if (!load_shader(&client)) return 1;
  if (!connect_wayland(&client)) {
    cleanup(&client);
    return 1;
  }
  if (!create_surface(&client)) {
    cleanup(&client);
    return 1;
  }
  spawn_feed(&client);

  // Initialize GL programs before the first configure arrives. The EGL
  // context is created lazily in on_configure; compile programs there.
  bool gl_ready = false;
  // The EGL context does not exist yet, so compile after the first configure
  // inside the loop. Deferred initialization is handled by the flag below.
  (void)gl_ready;

  // Wait for the first configure, then initialize GL before drawing.
  // (wl_display_roundtrip can block, so rely on the main loop instead.)
  bool initialized_gl = false;
  while (running && !initialized_gl) {
    // Run a tiny loop until the compositor configures us, then set up GL.
    while (wl_display_prepare_read(client.display) != 0) {
      if (wl_display_dispatch_pending(client.display) < 0) {
        running = 0;
        break;
      }
    }
    if (!running) break;
    if (wl_display_flush(client.display) < 0 && errno != EAGAIN) {
      running = 0;
      break;
    }
    if (client.configured && client.egl_surface != EGL_NO_SURFACE) {
      // A read was prepared at the top of this iteration. Cancel it before
      // leaving the pre-loop so main_loop can prepare reads again.
      wl_display_cancel_read(client.display);
      eglMakeCurrent(client.egl_display, client.egl_surface,
                     client.egl_surface, client.egl_context);
      if (!init_gl(&client)) {
        running = 0;
        break;
      }
      initialized_gl = true;
      break;
    }
    struct pollfd descriptor;
    descriptor.fd = wl_display_get_fd(client.display);
    descriptor.events = POLLIN;
    descriptor.revents = 0;
    int ready = poll(&descriptor, 1, -1);
    if (ready < 0) {
      wl_display_cancel_read(client.display);
      if (errno == EINTR) continue;
      running = 0;
      break;
    }
    if (descriptor.revents & POLLIN) {
      if (wl_display_read_events(client.display) < 0 ||
          wl_display_dispatch_pending(client.display) < 0) {
        running = 0;
        break;
      }
    } else {
      wl_display_cancel_read(client.display);
      if (descriptor.revents & (POLLERR | POLLHUP)) {
        running = 0;
        break;
      }
    }
  }
  if (!running) {
    cleanup(&client);
    return 1;
  }

  main_loop(&client);
  cleanup(&client);
  return 0;
}
