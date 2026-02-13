# AIGC Thunk Layer Project

## WHAT - 项目概述

这是 AIGC 加速卡的驱动和用户态接口层项目，包含：

- **kmd/** - Linux 内核驱动模块 (Kernel Mode Driver)
- **thunk/** - 用户态库，封装 ioctl 接口供 UMD 调用
- **common/** - kmd 和 thunk 共享的头文件（ioctl 定义、数据结构）

## WHY - 项目用途

为 AIGC 加速硬件提供完整的软件栈支持：
- 内核驱动管理硬件资源（显存分配、DMA、中断、页表）
- thunk 层为上层 UMD (User Mode Driver) 提供稳定的 C++ API

## HOW - 开发指南

### 编译内核驱动
```bash
cd kmd/aigc && make -j$(nproc)
# 特殊编译选项：
# make FALLBACK_ENABLE=y  # 内存 fallback 到其他 NUMA 节点
# make PARTIAL_GOOD=y     # partial good 场景
```

### 编译 thunk 库
```bash
cd thunk && mkdir build && cd build && cmake .. && make
sudo make install  # 安装到 /usr/local/ajthunk
```

### 加载驱动
```bash
sudo insmod kmd/aigc/aigc.ko
# 可选参数: cluster_num=4, pg_offset=0x..., pg_size=0x...
```

### 代码验证
修改 kmd 代码后务必编译验证：`cd kmd/aigc && make`

## 详细文档索引

根据任务需要，阅读以下文档获取详细信息：

| 文档 | 路径 | 适用场景 |
|------|------|----------|
| 架构设计 | `agent_docs/architecture.md` | 理解整体架构、核心数据结构 |
| 内存管理 | `agent_docs/memory_management.md` | 显存分配/释放相关开发 |
| 添加 ioctl | `agent_docs/adding_new_ioctl.md` | 新增驱动接口 |
| 测试指南 | `agent_docs/testing_guide.md` | 编写和运行测试 |

## 关键文件快速索引

| 需求 | 参考文件 |
|------|----------|
| 添加新 ioctl | `common/aip_ioctl_nr.h`, `common/aip_ioctl.h`, `kmd/aigc/common/include/aigc_ioctl_tab.h` |
| 内存管理 | `kmd/aigc/kmdlib/aigc_mem_handle.c` |
| 设备 fops | `kmd/aigc/kmdlib/aigc_fops.c` |
| 页表操作 | `kmd/aigc/kmdlib/aigc_page_table.c` |
| OS 抽象层 | `kmd/aigc/os_interface.c` |
| 硬件架构 | `kmd/aigc/kmdlib/hal/grace/` |

