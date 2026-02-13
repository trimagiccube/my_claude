# 测试指南

## 内核模块测试

### 编译测试程序

```bash
cd kmd/test
make
```

生成 `test` 可执行文件。

### 运行测试

```bash
# 查看所有测试用例
./test -l

# 运行指定测试
./test -c <test_case_name>

# 运行所有测试
./test -a
```

### 常用测试用例

| 测试名 | 说明 |
|--------|------|
| `mem_alloc_test` | 内存分配/释放 |
| `mem_dma_h2d_copy_stress_test` | DMA 压力测试 |
| `aigc_get_prop_info` | 获取硬件属性 |
| `multiple_process_test` | 多进程测试 |
| `cluster_hash_en_test` | Cluster hash 测试 |

### 测试脚本

```bash
# 批量测试
cd kmd/scripts
./kmd_test.sh

# 查看测试结果
cat kmd-test-result-*
```

## 编写新测试用例

### 测试框架

在 `kmd/test/kmd_test.c` 中：

```c
// 1. 定义测试函数
static int my_new_test(struct run_env *env)
{
    int rc = 0;
    
    // 测试逻辑
    rc = some_operation(env);
    if (rc) {
        printf("[Failed] my_new_test: %d\n", rc);
        return -1;
    }
    
    printf("[Pass] my_new_test\n");
    return 0;
}

// 2. 注册到 case_list
struct ktest_case case_list[] = {
    // ... 现有测试
    {"my_new_test", my_new_test},
};
```

### 测试环境结构

```c
struct run_env {
    device_handle_t h_device;    // 设备句柄
    THUNK_GET_PROP props;        // 硬件属性
    struct context *ctx;         // 当前上下文
};

struct context {
    context_handle_t h_ctx;      // 上下文句柄
    struct aigc_queue *queue;    // 命令队列
};
```

### 内存分配测试示例

```c
static int mem_alloc_test(struct run_env *env)
{
    THUNKIF_CREATE_ALLOCATION_DESC desc = {0};
    THUNKIF_CREATE_ALLOCATION_HANDLE handle = {0};
    int rc;

    // 分配 4MB 显存
    desc.size = 4 * 1024 * 1024;
    desc.heap = MH_DEVICE;
    desc.alignment = 4096;

    rc = IX_mem_alloc(env->h_device, &desc, &handle);
    if (rc) {
        printf("alloc failed: %d\n", rc);
        return -1;
    }

    printf("alloc success, handle: %lx, dva: %lx\n", 
           handle.hAllocation, handle.deviceVirtualAddr);

    // 释放
    THUNKIF_DESTROY_ALLOCATION_DESC free_desc = {
        .hAllocation = handle.hAllocation
    };
    rc = IX_mem_free(env->h_device, &free_desc);
    
    return rc;
}
```

## 内核调试

### 查看内核日志

```bash
dmesg -w | grep aigc
```

### 日志级别

在 `os_interface.c` 中控制：

| 宏 | 说明 |
|----|------|
| `aigc_err()` | 错误，总是输出 |
| `aigc_warn()` | 警告 |
| `aigc_info()` | 信息 |
| `aigc_dbg()` | 调试，需开启 DEBUG |

### sysfs 调试接口

```bash
# 查看设备信息
cat /sys/class/aigc/aigc0/device_info

# 调试命令
echo "cmd param" > /sys/class/aigc/aigc0/debug
```

## thunk 测试

### 编译

```bash
cd thunk/build
cmake ..
make
```

### 运行 thunk 测试

```bash
cd thunk/kmt/test
./thunk_test
```

## CI/CD

项目使用 GitLab CI，配置在 `.gitlab-ci.yml`：

```yaml
stages:
  - build
  - test

build_kmd:
  script:
    - cd kmd/aigc && make

test_kmd:
  script:
    - cd kmd/test && make && ./test -a
```

## 故障排查

### 常见问题

| 问题 | 排查方法 |
|------|----------|
| insmod 失败 | `dmesg` 查看错误信息 |
| ioctl 返回 -1 | 检查 errno，`perror()` |
| 内存分配失败 | 检查显存使用量，是否 OOM |
| 设备无响应 | 检查 PCIe link，`lspci -vvv` |

### 调试工具

```bash
# 查看模块信息
modinfo aigc.ko

# 查看内存映射
cat /proc/iomem | grep aigc

# PCIe 信息
lspci -vvv -d xxxx:xxxx
```
