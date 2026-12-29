// 项目许可见 LICENSE，第三方声明见 NOTICE。
// 内存操作的兜底工具：先 vm_region_64 确认页可读，写前临时放开写权限，写完还原原 protection。
// 所有 Mach-O 头 / dyld 镜像表改写都走这里，避免读/写不可读页导致宿主闪退。
#import <Foundation/Foundation.h>
#import <mach/mach.h>
#import <mach/vm_region.h>
#include <string.h>
#include <stdint.h>

static inline BOOL DTempleSuSafeReadable(const void *p) {
    if (!p) return NO;
    vm_address_t addr = (vm_address_t)p;
    vm_size_t size = 0;
    vm_region_basic_info_data_64_t info;
    mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t object = MACH_PORT_NULL;
    kern_return_t kr = vm_region_64(mach_task_self(), &addr, &size, VM_REGION_BASIC_INFO_64,
                                    (vm_region_info_t)&info, &count, &object);
    if (kr != KERN_SUCCESS) return NO;
    return (info.protection & VM_PROT_READ) != 0;
}

static inline BOOL DTempleSuSafeWrite(void *dst, const void *src, size_t len) {
    if (!dst || !src || len == 0) return NO;
    vm_address_t addr = (vm_address_t)dst;
    vm_size_t size = 0;
    vm_region_basic_info_data_64_t info;
    mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t object = MACH_PORT_NULL;
    kern_return_t kr = vm_region_64(mach_task_self(), &addr, &size, VM_REGION_BASIC_INFO_64,
                                    (vm_region_info_t)&info, &count, &object);
    if (kr != KERN_SUCCESS) return NO;
    if (!(info.protection & VM_PROT_READ)) return NO;
    vm_address_t start = (vm_address_t)dst & ~(vm_page_size - 1);
    vm_address_t end = ((vm_address_t)dst + len + vm_page_size - 1) & ~(vm_page_size - 1);
    vm_prot_t old = info.protection;
    // 不改 EXECUTE 位（避免 W^X 页同时可写可执行），只临时加 WRITE|COPY，写完还原
    vm_prot_t tmp = (vm_prot_t)((old & ~VM_PROT_EXECUTE) | VM_PROT_WRITE | VM_PROT_COPY);
    if (vm_protect(mach_task_self(), start, end - start, FALSE, tmp) != KERN_SUCCESS) return NO;
    memcpy(dst, src, len);
    vm_protect(mach_task_self(), start, end - start, FALSE, old);
    return YES;
}
