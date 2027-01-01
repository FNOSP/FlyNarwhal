# Linux 应用中的完整 libmpv

Linux 客户端不再从系统或 Ubuntu APT 获取 `libmpv`。每次 Debug、Profile 和 Release
构建都通过 `scripts/libmpv/fetch_libmpv.dart linux <x64|arm64>` 下载
`scripts/libmpv/libmpv.lock.json` 指向的不可变发布包，验证归档 SHA256 以及包内
`manifest.json` 的 mpv 提交、补丁摘要和各 `.so` SHA256。

- 首次 CMake 配置时，下载并解压到 `FLY_NARWHAL_LIBMPV_CACHE`（未设置时为
  `build/linux/libmpv_cache/<x86_64|aarch64>/`），并以临时 `mpv.pc` 提供锁定版本
  的头文件和链接库，供 `media_kit_video` Linux 插件编译。
- 构建完成后，`linux/cmake/ensure_full_libmpv.cmake` 把同一 SDK 复制到构建目录；
  `scripts/linux/bundle_full_libmpv.dart` 只从该 SDK 解析运行时闭包，修正 `$ORIGIN`
  RPATH，再放进应用 `lib/`。
- 桌面发布脚本 `scripts/release/build_desktop.dart` 在 Linux packaging 前运行相同
  的锁定下载与闭包打包，不读取 `/usr/lib/.../libmpv.so.2`。

构建机仍需要 GTK/Flutter Linux 依赖与 `patchelf`、`readelf`、`ldd`，但不需要安装
系统 `mpv` 或 `libmpv-dev`。旧入口 `scripts/linux/fetch_full_libmpv.dart` 保留为
转发封装，实际下载仍由统一释放锁定文件驱动。

运行库 ABI 以发布 manifest 记录的 glibc 基线和架构为准。许可与补丁源码溯源在锁定
发布包的 `licenses/`、各平台 `manifest.json` 和 `-source-build.json` 中。
