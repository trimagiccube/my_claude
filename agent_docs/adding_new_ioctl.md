# 添加新 ioctl 指南

## 概述

添加一个新的 ioctl 需要修改以下文件：

1. **common/aip_ioctl_nr.h** - 定义 ioctl 编号
2. **common/aip_common_ioctl.h** - 定义参数结构体
3. **common/aip_ioctl.h** - 定义 ioctl 宏
4. **kmd/aigc/common/include/aigc_ioctl_tab.h** - 注册处理函数
5. **kmd/aigc/kmdlib/aigc_fops.c** - 实现处理函数
6. **thunk/kmt/ixthunkif.cpp** - 封装用户态 API

## 步骤详解

### Step 1: 定义 ioctl 编号

文件: `common/aip_ioctl_nr.h`

```c
enum AIP_IOCTL
{
    AIP_MEM_CREATE      = 1,
    AIP_MEM_DESTROY     = 2,
    // ... 现有的 ioctl
    AIP_YOUR_NEW_IOCTL  = 18,  // 添加新编号，递增
};
```

### Step 2: 定义参数结构体

文件: `common/aip_common_ioctl.h`

```c
typedef struct ioctl_your_new_args
{
    // 输入参数
    u64 input_param1;
    u32 input_param2;
    
    // 输出参数  
    u64 output_result;
} ioctl_your_new_args_t;
```

**注意**: 结构体需要在 kmd 和 thunk 间共享，字段对齐要一致。

### Step 3: 定义 ioctl 宏

文件: `common/aip_ioctl.h`

```c
// _IOR  - 只读 (内核 → 用户)
// _IOW  - 只写 (用户 → 内核)
// _IOWR - 读写 (双向)
#define AIP_YOUR_NEW_IOCTL_CMD _IOWR(0x81, AIP_YOUR_NEW_IOCTL, struct ioctl_your_new_args)
```

### Step 4: 注册处理函数

文件: `kmd/aigc/common/include/aigc_ioctl_tab.h`

```c
AIGC_IOCTL_DESC(AIP_MEM_CREATE,        aigc_ioctl_mem_create),
AIGC_IOCTL_DESC(AIP_MEM_DESTROY,       aigc_ioctl_mem_destroy),
// ... 现有的
AIGC_IOCTL_DESC(AIP_YOUR_NEW_IOCTL,    aigc_ioctl_your_new),  // 添加
```

### Step 5: 实现处理函数

文件: `kmd/aigc/kmdlib/aigc_fops.c`

```c
long aigc_ioctl_your_new(void *private_data, void *arg)
{
    struct aigc_vdev *vdev = (struct aigc_vdev *)private_data;
    struct aigc_lib_device *lib_dev = vdev->lib_dev;
    struct ioctl_your_new_args ioc_arg = {0};
    int ret = 0;

    // 1. 从用户态拷贝参数
    if (os_memcpy_from_user(&ioc_arg, arg, sizeof(ioc_arg)))
        return -EFAULT;

    // 2. 参数校验
    if (ioc_arg.input_param1 == 0) {
        aigc_err(lib_dev, "invalid param\n");
        return -EINVAL;
    }

    // 3. 执行业务逻辑
    ret = do_your_operation(lib_dev, &ioc_arg);
    if (ret) {
        aigc_err(lib_dev, "operation failed: %d\n", ret);
        return ret;
    }

    // 4. 拷贝结果回用户态
    if (os_memcpy_to_user(arg, &ioc_arg, sizeof(ioc_arg)))
        return -EFAULT;

    return 0;
}
```

### Step 6: 封装用户态 API

文件: `thunk/kmt/ixthunkif.cpp`

```cpp
UMD_RESULT Thunk_YourNewApi(KDEVICE_HANDLE hDevice, YOUR_PARAM* pParam)
{
    UMD_RESULT ret = IXUMD_OK;
    ioctl_your_new_args args = {};
    
    // 填充参数
    args.input_param1 = pParam->xxx;
    args.input_param2 = pParam->yyy;
    
    // 调用 ioctl
    int err = ioctl(hDevice, AIP_YOUR_NEW_IOCTL_CMD, &args);
    if (err) {
        ret = RetCast(err);
        return ret;
    }
    
    // 提取结果
    pParam->result = args.output_result;
    
    return ret;
}
```

文件: `thunk/kmt/thunkif.h` - 声明 API

```cpp
UMD_RESULT Thunk_YourNewApi(KDEVICE_HANDLE hDevice, YOUR_PARAM* pParam);
```

## 编译验证

```bash
# 编译内核模块
cd kmd/aigc && make -j$(nproc)

# 编译 thunk
cd thunk/build && make
```

## 测试

在 `kmd/test/kmd_test.c` 中添加测试用例：

```c
static int test_your_new_ioctl(struct run_env *env)
{
    YOUR_PARAM param = {0};
    param.xxx = test_value;
    
    int rc = IX_your_new_api(env->h_device, &param);
    if (rc) {
        printf("test failed: %d\n", rc);
        return -1;
    }
    
    printf("result: %lx\n", param.result);
    return 0;
}
```

## Checklist

- [ ] ioctl 编号唯一且递增
- [ ] 参数结构体字段对齐
- [ ] 内核函数有参数校验
- [ ] 正确处理 `copy_from_user`/`copy_to_user` 失败
- [ ] 错误码使用标准 Linux errno
- [ ] 添加了必要的日志 (`aigc_err`/`aigc_dbg`)
- [ ] 编译通过无警告
- [ ] 添加了测试用例
