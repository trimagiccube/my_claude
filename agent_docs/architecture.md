# AIGC 驱动架构设计

## 整体架构

```
┌─────────────────────────────────────────────────────────────┐
│                    User Space (UMD)                         │
├─────────────────────────────────────────────────────────────┤
│                    thunk (ixthunkif.cpp)                    │
│                    ioctl wrapper layer                      │
├─────────────────────────────────────────────────────────────┤
│                    Kernel Space (KMD)                       │
│  ┌─────────────────────────────────────────────────────┐   │
│  │                   aigc_fops.c                        │   │
│  │              (ioctl dispatch layer)                  │   │
│  └─────────────────────────────────────────────────────┘   │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌────────────┐    │
│  │ mem_hdl  │ │ page_tbl │ │ cmd/ring │ │   ctx      │    │
│  │ 内存管理  │ │ 页表管理  │ │ 命令队列  │ │ 上下文管理 │    │
│  └──────────┘ └──────────┘ └──────────┘ └────────────┘    │
│  ┌─────────────────────────────────────────────────────┐   │
│  │                   HAL Layer                          │   │
│  │          (hal/grace/grace_arch.c)                    │   │
│  └─────────────────────────────────────────────────────┘   │
│  ┌─────────────────────────────────────────────────────┐   │
│  │               os_interface.c                         │   │
│  │            (OS abstraction layer)                    │   │
│  └─────────────────────────────────────────────────────┘   │
├─────────────────────────────────────────────────────────────┤
│                    Hardware (AIGC Card)                     │
└─────────────────────────────────────────────────────────────┘
```

## 核心数据结构

### 设备层级

```
aigc (PCIe 设备)
  └── aigc_lib_device (逻辑设备，包含硬件资源)
        ├── hal (硬件抽象层)
        ├── numa_node[] (NUMA 内存节点)
        ├── cmd_sched (命令调度器)
        └── all_vdevs (所有虚拟设备列表)
              └── aigc_vdev (进程级虚拟设备)
                    ├── ctx_head (上下文列表)
                    ├── mem_idr (内存句柄 IDR)
                    └── fence (fence 管理)
```

### 关键结构体定义位置

| 结构体 | 文件 | 用途 |
|--------|------|------|
| `struct aigc` | `aigc_drv.h` | PCIe 设备结构 |
| `struct aigc_lib_device` | `kmdlib/aigc_lib_dev.h:117` | 逻辑设备，管理所有硬件资源 |
| `struct aigc_vdev` | `kmdlib/aigc_vdev.h:19` | 进程级虚拟设备 |
| `struct aigc_ctx` | `kmdlib/aigc_ctx.h` | GPU 上下文 |
| `struct mem_handle` | `kmdlib/aigc_mem_handle.h` | 内存分配句柄 |

## 数据流

### 用户态 → 内核态

```
1. UMD 调用 thunk API (如 Thunk_Alloc)
2. thunk 封装 ioctl 参数，调用 ioctl()
3. 内核 aigc_fops.c 的 aigc_ioctl() 接收
4. 根据 ioctl number 分发到对应处理函数
5. 处理函数操作硬件/管理资源
6. 返回结果给用户态
```

### ioctl 分发表

定义在 `kmd/aigc/common/include/aigc_ioctl_tab.h`：
```c
AIGC_IOCTL_DESC(AIP_MEM_CREATE,     aigc_ioctl_mem_create),
AIGC_IOCTL_DESC(AIP_MEM_DESTROY,    aigc_ioctl_mem_destroy),
AIGC_IOCTL_DESC(AIP_QUEUE_SUBMIT,   aigc_ioctl_queue_submit),
...
```

## 模块职责

| 模块 | 文件 | 职责 |
|------|------|------|
| 驱动入口 | `aigc_drv.c` | PCIe probe/remove，设备初始化 |
| 文件操作 | `aigc_fops.c` | open/close/ioctl 处理 |
| 内存管理 | `aigc_mem_handle.c` | 显存分配/释放/映射 |
| 页表管理 | `aigc_page_table.c` | GPU 页表创建/更新 |
| 命令提交 | `aigc_cmd.c` | 命令打包和提交 |
| 硬件抽象 | `hal/grace/grace_arch.c` | 硬件寄存器操作 |
| OS 抽象 | `os_interface.c` | Linux 内核 API 封装 |

## NUMA 内存架构

驱动支持多 cluster NUMA 内存：

```
Die 0
  ├── Cluster 0 (numa_node[0][0])
  ├── Cluster 1 (numa_node[0][1])
  ├── Cluster 2 (numa_node[0][2])
  └── Cluster 3 (numa_node[0][3])
```

每个 cluster 有独立的内存池 (`gen_pool`)，支持：
- **DEV_NUMA**: 从指定 cluster 分配
- **DEV_UMA**: 跨 cluster 均匀分配
