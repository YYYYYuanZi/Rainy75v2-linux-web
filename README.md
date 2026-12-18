# Rainy75 V2 Linux WebHID 权限配置脚本

让 Linux 普通用户和 Chrome / Edge 网页驱动（[wobwxe.com](https://www.wobwxe.com/)）能直接读写 **Rainy75 V2**（VID `36b0`）的 `hidraw` 接口，支持 2.4G 接收器与有线双模式，兼容 Ubuntu Snap 版浏览器。

## 使用方法

插入 2.4G 接收器或连接 USB 数据线后运行：

```bash
sudo bash setup_rainy75_hid.sh
```

看到输出 `O_RDWR OK` 后，用 Chrome 或 Edge 打开网页驱动连接即可：

```bash
google-chrome https://www.wobwxe.com/
```

弹窗中选择 `Rainy75 V2 - 2.4G`（有多个同名项时优先选 vendor 接口）。

## 脚本做了什么

* **写入 udev 规则**：按真实 VID `36b0`（非易错写的 `036b`）配置 `/etc/udev/rules.d/60-rainy75.rules`，包含 `uaccess` 与 Snap 浏览器标签。
* **重放设备事件**：用 `--action=add` 触发 `hidraw`，解决默认 `udevadm trigger` 不刷新已插入设备权限的问题。
* **免拔插兜底**：若内核未即时刷新节点权限，自动通过 `chmod` / `setfacl` 临时补齐，无需手动拔插接收器。
* **实测读写权限**：自动切换回当前普通用户，实测每个 `/dev/hidraw*` 能否以 `O_RDWR` 打开。

## 常见问题

* **网页一直卡在“正在加载设备信息”**：2.4G 模式下回包需 5\~12 秒，网页可能超时，插 USB 线改用**有线模式**即可。
* **仍无法连接**：浏览器打开 `chrome://device-log` 查看报错，或用 `sudo lsof /dev/hidraw*` 检查节点是否被其他程序占用。

## 卸载

```bash
sudo rm -f /etc/udev/rules.d/60-rainy75.rules && sudo udevadm control --reload-rules
```

## 参考与协议

参考了 Linux 下罗技（Logitech `046d`）设备的 `udev` + Snap WebHID 规则写法。采用 MIT 协议开源。