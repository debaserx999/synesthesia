#include "embedder.h"
#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <thread>
#include <vulkan/vulkan.h>
#define VK(x)                                                                  \
  if ((x) != VK_SUCCESS) {                                                     \
    fprintf(stderr, "fail %s\n", #x);                                          \
    return 4;                                                                  \
  }
VkImage img;
std::atomic<int> result{0};
int main(int argc, char **argv) {
  if (argc != 4)
    return 2;
  FlutterEngineAOTDataSource src{};
  src.type = kFlutterEngineAOTDataSourceTypeElfPath;
  src.elf_path = argv[1];
  FlutterEngineAOTData aot;
  if (FlutterEngineCreateAOTData(&src, &aot) != kSuccess)
    return 1;
  FlutterRendererConfig cfg{};
  cfg.type = kVulkan;
  auto &v = cfg.vulkan;
  v.struct_size = sizeof(v);
  v.version = VK_API_VERSION_1_2;
  VkInstance inst;
  VkApplicationInfo ai{VK_STRUCTURE_TYPE_APPLICATION_INFO};
  ai.apiVersion = v.version;
  VkInstanceCreateInfo ic{VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO};
  ic.pApplicationInfo = &ai;
  const char *ie[] = {"VK_KHR_surface", "VK_KHR_wayland_surface"};
  ic.ppEnabledExtensionNames = ie;
  ic.enabledExtensionCount = 2;
  VK(vkCreateInstance(&ic, nullptr, &inst));
  v.instance = inst;
  v.enabled_instance_extension_count = 2;
  v.enabled_instance_extensions = ie;
  VkPhysicalDevice pd;
  uint32_t count = 1;
  VK(vkEnumeratePhysicalDevices(inst, &count, &pd));
  if (count != 1)
    return 4;
  v.physical_device = pd;
  VkDevice dev;
  float priority = 1;
  VkDeviceQueueCreateInfo qi{VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO};
  qi.queueCount = 1;
  qi.pQueuePriorities = &priority;
  VkDeviceCreateInfo dc{VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO};
  dc.queueCreateInfoCount = 1;
  dc.pQueueCreateInfos = &qi;
  const char *de[] = {"VK_KHR_swapchain"};
  dc.enabledExtensionCount = 1;
  dc.ppEnabledExtensionNames = de;
  v.enabled_device_extensions = de;
  v.enabled_device_extension_count = 1;
  VkPhysicalDeviceFeatures ft;
  vkGetPhysicalDeviceFeatures(pd, &ft);
  dc.pEnabledFeatures = &ft;
  VK(vkCreateDevice(pd, &dc, nullptr, &dev));
  v.device = dev;
  VkQueue queue;
  vkGetDeviceQueue(dev, 0, 0, &queue);
  v.queue = queue;
  VkImageCreateInfo im{VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO};
  im.imageType = VK_IMAGE_TYPE_2D;
  im.format = VK_FORMAT_B8G8R8A8_UNORM;
  im.extent = {480, 270, 1};
  im.mipLevels = im.arrayLayers = 1;
  im.samples = VK_SAMPLE_COUNT_1_BIT;
  im.usage = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT |
             VK_IMAGE_USAGE_TRANSFER_SRC_BIT | VK_IMAGE_USAGE_TRANSFER_DST_BIT |
             VK_IMAGE_USAGE_SAMPLED_BIT;
  VK(vkCreateImage(dev, &im, nullptr, &img));
  VkMemoryRequirements mr;
  vkGetImageMemoryRequirements(dev, img, &mr);
  VkMemoryAllocateInfo ma{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO};
  ma.allocationSize = mr.size;
  ma.memoryTypeIndex = __builtin_ctz(mr.memoryTypeBits);
  VkDeviceMemory mem;
  VK(vkAllocateMemory(dev, &ma, nullptr, &mem));
  VK(vkBindImageMemory(dev, img, mem, 0));
  v.get_instance_proc_address_callback = [](void *, void *instance,
                                            const char *name) -> void * {
    return (void *)vkGetInstanceProcAddr((VkInstance)instance, name);
  };
  v.get_next_image_callback = [](void *, const FlutterFrameInfo *) {
    return FlutterVulkanImage{sizeof(FlutterVulkanImage), (uint64_t)img,
                              VK_FORMAT_B8G8R8A8_UNORM};
  };
  v.present_image_callback = [](void *, const FlutterVulkanImage *) {
    return true;
  };
  FlutterProjectArgs a{};
  a.struct_size = sizeof(a);
  a.assets_path = argv[2];
  a.icu_data_path = argv[3];
  a.aot_data = aot;
  a.log_message_callback = [](const char *, const char *msg, void *) {
    fprintf(stderr, "%s\n", msg);
    if (strstr(msg, "RUN_OK"))
      result = 1;
    if (strstr(msg, "RUN_FAIL"))
      result = -1;
  };
  const char *flags[] = {"test", "--enable-impeller"};
  a.command_line_argc = 2;
  a.command_line_argv = flags;
  a.shutdown_dart_vm_when_done = true;
  FlutterEngine e;
  if (FlutterEngineRun(FLUTTER_ENGINE_VERSION, &cfg, &a, nullptr, &e) !=
      kSuccess)
    return 2;
  FlutterWindowMetricsEvent m{};
  m.struct_size = sizeof(m);
  m.width = 480;
  m.height = 270;
  m.pixel_ratio = 1;
  FlutterEngineSendWindowMetricsEvent(e, &m);
  for (int i = 0; i < 300 && !result; i++)
    std::this_thread::sleep_for(std::chrono::milliseconds(100));
  fprintf(stderr, "shutdown\n");
  FlutterEngineShutdown(e);
  fprintf(stderr, "collect\n");
  FlutterEngineCollectAOTData(aot);
  vkDeviceWaitIdle(dev);
  vkDestroyImage(dev, img, nullptr);
  vkFreeMemory(dev, mem, nullptr);
  vkDestroyDevice(dev, nullptr);
  vkDestroyInstance(inst, nullptr);
  fprintf(stderr, "done\n");
  std::_Exit(result == 1 ? 0 : 3);
}
