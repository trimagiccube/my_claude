# 显存管理指南

## 内存类型

### 堆类型 (MemHeap)

定义在 `kmdlib/aigc_mem_handle.h:12`：

| 类型 | 值 | 说明 |
|------|-----|------|
| `MH_UNDEFINED` | 0x0 | 未定义 |
| `MH_HOST` | 0x1 | 系统内存，设备不可访问 |
| `MH_DEVICE` | 0x2 | 设备显存 |
| `MH_OTHER_DEVICE` | 0x3 | 其他 PCIe 设备内存 |

### NUMA 模式 (MemNuma)

| 模式 | 说明 |
|------|------|
| `DEV_UMA` | 统一内存访问，跨所有 cluster 均匀分配 |
| `DEV_NUMA` | 非统一内存访问，从指定 cluster 分配 |

## 核心数据结构

### mem_handle

```c
struct mem_handle {
    u8 hdl_type;        // AIGC_MHT_MEM, AIGC_MHT_IB 等
    u8 heap;            // MH_HOST, MH_DEVICE
    u8 numa_mode;       // DEV_UMA, DEV_NUMA  
    u8 numa_node;       // 指定的 NUMA 节点
    u64 size;           // 分配大小
    u64 flags;          // AIGC_MF_* 标志
    struct aigc_vm_pma *pma;  // 物理内存分配信息
    struct aigc_xfer *xfer;   // DMA 传输信息
};
```

### aigc_vm_pma

```c
struct aigc_vm_pma {
    u64 size;
    u8 numa_node;       // 0xff 表示 UMA 模式
    struct aigc_lm lm[NUMA_NUM];  // 各 cluster 的分配信息
    struct os_kref refcount;
};
```

## 分配流程

### 设备内存分配 (DEV_NUMA 模式)

```
mem_handle_dev_mem_alloc()
    │
    ├── 1. 根据 numa_node 确定 cluster
    │       diter = numa_node / GRACE_CLUSTER_PER_DIE
    │       citer = numa_node % GRACE_CLUSTER_PER_DIE
    │
    ├── 2. 获取对应的内存池
    │       pool = lib_dev->numa_node[diter][citer].mem_pool
    │
    ├── 3. 从 gen_pool 分配
    │       dpa = os_gen_pool_dma_alloc_align(pool, size, ...)
    │
    └── 4. 更新统计
            vdev->mem_used += size
            os_write_this_cpu_ptr(size, citer)
```

### 设备内存分配 (DEV_UMA 模式)

```
mem_handle_dev_mem_alloc()
    │
    ├── 1. 遍历所有 cluster
    │       for each die
    │         for each cluster
    │
    ├── 2. 每个 cluster 分配 size/NUMA_NUM
    │       dpa = os_gen_pool_dma_alloc_align(pool, size/NUMA_NUM, ...)
    │
    └── 3. 记录每个 cluster 的分配信息
            pma->lm[ccounter].dpa = dpa
            pma->lm[ccounter].pool = pool
```

## 释放流程

```
mem_handle_free_dev_mem() (kmdlib/aigc_mem_handle.c:794)
    │
    ├── 1. 更新 per-CPU 统计
    │       if (numa_mode == DEV_NUMA)
    │           os_write_this_cpu_ptr(-size, numa_node)
    │       else (UMA)
    │           for each cluster
    │               os_write_this_cpu_ptr(-size/N, cluster)
    │
    └── 2. 释放 pma
            os_kref_put(&pma->refcount, vm_pma_free)
                │
                └── vm_pma_free()
                        os_gen_pool_free(pool, dpa, size)
```

## 内存统计

### Per-CPU 变量

```c
DEFINE_PER_CPU(u64 [4], per_cluster_size);  // aigc_drv.c
```

每个 CPU 维护各 cluster 的内存使用量，避免锁竞争。

### 统计 API

| 函数 | 用途 |
|------|------|
| `os_write_this_cpu_ptr(data, cluster)` | 更新当前 CPU 的 cluster 统计 |
| `os_read_all_cpu_ptr()` | 读取所有 CPU 的总使用量 |
| `os_read_all_cpu_ptr_cluster(n)` | 读取 cluster n 的总使用量 |

## 内存标志 (AIGC_MF_*)

定义在 `kmdlib/aigc_mem_handle.h:39`：

| 标志 | 值 | 说明 |
|------|-----|------|
| `AIGC_MF_CPU_VISABLE` | 0x01 | CPU 可见 |
| `AIGC_MF_USER_PTR` | 0x04 | 用户态分配的内存 |
| `AIGC_MF_SHARED` | 0x10 | 共享内存 |
| `AIGC_MF_NUMA` | 0x800 | NUMA 感知分配 |
| `AIGC_MF_REMOTE_NODE` | 0x4000 | 远程节点内存 |

## OOM 处理

### FALLBACK 机制

编译时启用 `make FALLBACK_ENABLE=y`：
- NUMA 模式下，如果指定 cluster 内存不足
- 自动尝试从其他 cluster 分配

### 分配失败

```c
if (!dpa) {
    aigc_err(lib_dev, "aigc oom for die:%x, cluster:%x\n", ...);
    goto destroy_pma;  // 清理已分配资源
}
```
