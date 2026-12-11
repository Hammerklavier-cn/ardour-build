# 用 MSYS2 UCRT64 构建 Windows 版 Ardour

本文记录在本机用 MSYS2 的 UCRT64 环境构建 Ardour 的方法，以及为此安装的软件包，
方便日后清除或重建。GitHub Actions 使用同一套依赖和脚本，见
`.github/workflows/build-windows-msys2.yml` 和 `.github/msys2/`。

从源码构建的 Ardour 没有时长限制：限制逻辑只有在 configure 时传入 `--freebie`
才会编进去，这里的构建不传这个参数。

## 环境

- Windows 10 及以上。UCRT64 构建依赖系统的 UCRT 运行库，Windows 10 起自带
- MSYS2，安装在本机 `C:\msys64`
- 在 **MSYS2 UCRT64** shell 中操作（`MSYSTEM=UCRT64`）。不要用 MINGW64：
  MSYS2 已经不为 MINGW64 提供 glibmm、lilv、rubberband、aubio 等依赖

## 安装的软件包

显式安装 25 个包，连同依赖实际新增 84 个。安装前的完整包列表保存在
`C:\msys64\tmp\opencode\ardour-pkgs-before.txt`，安装后的是 `ardour-pkgs-after.txt`，
两者之差是 `ardour-pkgs-added.txt`。

全部是 UCRT64 包，包名带 `mingw-w64-ucrt-x86_64-` 前缀：

| 包 | 版本 | 用途 |
|---|---|---|
| boost | 1.92.0 | 头文件库，configure 会检查版本 |
| glibmm | 2.66.10 | glib 的 C++ 封装 |
| cairomm | 1.14.6 | cairo 的 C++ 封装 |
| pangomm | 2.46.5 | pango 的 C++ 封装 |
| libsndfile | 1.2.2 | 音频文件读写 |
| liblo | 0.36 | OSC |
| taglib | 2.3.2 | 音频文件标签 |
| vamp-plugin-sdk | 2.10.0 | 分析插件（节拍跟踪、音高检测） |
| rubberband | 4.0.0 | 时间伸缩 |
| aubio | 0.4.9 | 音频分析（拍点检测等） |
| fftw | 3.3.11 | FFT，Ardour 用单精度版 `fftw3f` |
| lilv | 0.28.0 | LV2 插件加载 |
| lv2 | 1.18.10 | LV2 插件头文件和核心插件 |
| serd | 0.32.10 | LV2 依赖，Turtle 解析 |
| sord | 0.16.22 | LV2 依赖，RDF 存储 |
| sratom | 0.6.22 | LV2 依赖，Atom 序列化 |
| libusb | 1.0.30 | USB 设备访问，配合 hidapi |
| hidapi | 0.15.0 | HID 控制器支持 |
| libwebsockets | 4.5.8 | WebSocket 控制接口 |
| jack2 | 1.9.22 | JACK 后端需要的头文件和 `libjack64.dll` |
| portaudio-asio | 19.7.0 | PortAudio 后端，含 ASIO 支持 |
| drmingw | 0.9.11 | 崩溃时生成转储文件 |
| soundtouch | 2.4.1 | 音高变换 |
| gettext-tools | 1.0 | `msgfmt`，生成翻译 |
| make | 4.4.1 | 构建工具 |

`asiosdk`（ASIO SDK）作为 `portaudio-asio` 的依赖被自动安装。

`curl`、`glib2`、`pkgconf`、`gcc`、`python` 本机原本已安装，没有重复安装。

### 清除方法

删除这 25 个包，`-Rs` 会连带删除不再被其他包依赖的包：

```bash
pacman -Rs --noconfirm mingw-w64-ucrt-x86_64-{boost,glibmm,cairomm,pangomm,libsndfile,liblo,taglib,vamp-plugin-sdk,rubberband,aubio,fftw,lilv,lv2,serd,sord,sratom,libusb,hidapi,libwebsockets,jack2,portaudio-asio,drmingw,soundtouch,gettext-tools,make}
```

清除后和 `ardour-pkgs-before.txt` 对比确认：

```bash
pacman -Q > /c/msys64/tmp/opencode/ardour-pkgs-now.txt
diff /c/msys64/tmp/opencode/ardour-pkgs-before.txt /c/msys64/tmp/opencode/ardour-pkgs-now.txt
```

## 本地构建

构建和打包各有一个脚本，本地和 GitHub Actions 共用：

- `.github/msys2/build.sh`：打补丁、configure、编译、生成翻译、安装
- `.github/msys2/package.sh`：整理成独立目录并打成 zip
- `.github/msys2/fetch-extras.sh`：下载随包分发的额外内容，见“随包分发的额外内容”

### 目录

| 路径 | 内容 | 清除方法 |
|---|---|---|
| 仓库内的 `build/` | 编译中间文件，已在 `.gitignore` 中 | `rm -rf build` |
| `C:\msys64\tmp\opencode\ardour-stage\inst` | `build.sh` 的安装结果 | 直接删除 |
| `C:\msys64\tmp\opencode\ardour-stage\out` | 打包目录和 zip | 直接删除 |
| `C:\msys64\tmp\opencode\extras` | 额外内容的下载文件 | 直接删除 |
| `C:\msys64\tmp\opencode\ardour-*.log` | 各步骤的日志 | 直接删除 |
| `C:\msys64\tmp\opencode\ardour-pkgs-*.txt` | 包列表记录 | 确认不需要后删除 |
| `C:\Users\q5vsx\AppData\Local\Ardour9` | Ardour 的用户配置目录，试运行时创建 | 不再使用本构建时删除 |

### 步骤

在 UCRT64 shell 中进入仓库根目录：

```bash
export ARDOUR_PREFIX=C:/msys64/tmp/opencode/ardour-stage/inst
export ARDOUR_OUT_DIR=C:/msys64/tmp/opencode/ardour-stage/out
export ARDOUR_EXTRAS_DIR=C:/msys64/tmp/opencode/extras
bash .github/msys2/build.sh        # 24 线程的机器上约 40 分钟
bash .github/msys2/fetch-extras.sh # 已下载的文件会跳过
bash .github/msys2/package.sh      # 输出 zip 的路径
```

zip 名为 `Ardour-<版本>-w64-ucrt64-unofficial.zip`，解压后运行 `bin` 目录里的
`ardour-<版本>.exe`。

版本号来自 `git describe`。在 `workflow/windows-build` 分支上构建时，分支自己的提交也会
计入版本号（官方 9.11 之后有 61 个提交，加上本分支的提交就是 9.11.64）。
GitHub Actions 构建的是输入的官方 tag 或 commit，没有这个问题。

### 构建脚本的几个要点

- **Python**：必须用 `/ucrt64/bin/python`，不要用 MSYS 的 `/usr/bin/python`。前者是原生
  Windows 版，`sys.platform` 为 `win32`，Ardour 的构建脚本据此选择 Windows 专用逻辑
- **编译器**：机器上如果装有 Visual Studio，waf 会自动选中 MSVC，所以脚本用
  `--check-c-compiler=gcc --check-cxx-compiler=g++` 显式指定 gcc
- **音频后端**：脚本用 `--with-backends=dummy,jack,portaudio`，三个后端都编译。
  PortAudio 是默认后端；JACK 后端给运行了 JACK 服务的用户使用，它需要的
  `libjack64.dll` 由打包脚本放进包里
- **补丁**：`.github/msys2/patches/` 里的补丁在 configure 之前应用到源码树，见下一节
- **翻译**：`waf i18n` 会改写源码树里的 `.po` 文件，这是正常现象，用
  `git checkout -- '*.po'` 恢复即可

### 源码补丁

`0001-portaudio-keep-utf8-device-names.patch` 修复一个启动失败：音频设备名含有非 ASCII
字符时（例如中文系统上的“Microsoft 声音映射器”），Ardour 启动即退出，并提示
`audio-midi engine setup failed`。

原因是 PortAudio 返回的设备名是 UTF-8，而 GLib 把系统区域编码认成 GBK，原有的
`Glib::locale_to_utf8` 转换失败并抛出异常。补丁让已是 UTF-8 的名字直接通过。

`0003-engine-dialog-prefer-default-backend.patch` 让引擎对话框在首次启动时默认选中
名字里带 "(default)" 的后端，也就是 PortAudio。后端按名字排序，不加这个补丁时默认选中的
是 JACK，没有运行 JACK 服务的用户点“开始”会连接失败，只能自己在下拉框里更换。
用户保存过引擎设置后，Ardour 恢复保存的设置，不受这个补丁影响。

## 随包分发的额外内容

官方 Windows 发行版除了程序本体还捆绑了一些现成的程序和内容。`fetch-extras.sh` 把它们
下载到 `ARDOUR_EXTRAS_DIR`，`package.sh` 在设置了这个变量时把它们放进包里。
GitHub Actions 的 workflow 也会下载并打包它们。

| 内容 | 作用 | 位置 |
|---|---|---|
| harvid v0.9.1、xjadeo v0.8.15 | 视频时间线：解码视频、显示画面窗口 | `video/` |
| Ardour 自带素材 | 入门用的循环和 MIDI 素材 | `share/ardour9/media/` |
| Harrison LV2 效果器 | EQ、压缩等 36 个插件 | `lib/ardour9/LV2/` |

包根目录的 `bundled-extras.txt` 记录了各项的版本。

### 视频工具的启动方式

Ardour 在 Windows 上通过注册表查找 harvid 和 xjadeo，zip 包不写注册表，所以直接运行
exe 时找不到它们。需要视频时间线时，运行包根目录的 `start-with-video.bat` 而不是 exe。
这个脚本通过环境变量把视频工具交给 Ardour，不需要管理员权限。

### 已知限制

- 这些文件是官方为它自己的构建编译的，下载地址不提供校验和，脚本无法验证文件完整性
- Harrison 插件只验证了能被加载和识别（共 36 个），在 Ardour 里实际使用没有测试。
  其中一部分插件界面是商业授权，对外分发前请确认条款
- x42 的 gmsynth（General MIDI 合成器）没有包含：它的 Windows 版下载地址已经失效。
  Ardour 自带的 `a-fluidsynth` 插件功能相同

## 打包说明

### 包的布局

和官方 Windows 包一致，可以解压到任意位置：

```text
Ardour-<版本>-w64-ucrt64-unofficial/
├── bin/                      主程序、它依赖的全部 DLL、命令行工具
├── lib/ardour9/              音频后端、声像器、控制面板、LV2 插件
├── lib/gtk-2.0/engines/      clearlooks 主题引擎
├── share/                    ardour9 的资源和翻译
├── video/                    harvid 和 xjadeo
└── start-with-video.bat      带视频工具启动 Ardour
```

Ardour 以 exe 所在目录为基准查找资源，所以 exe 必须在 `bin` 里，`lib` 和 `share`
与 `bin` 并列。

### DLL 的收集

MSYS2 的运行时 DLL 用 dep-pack 收集。它用 ldd 分析每个 exe 和 DLL 的依赖，把缺少的
从 `/ucrt64/bin` 复制到 `bin`。两点需要注意：

- dep-pack 每次只接受一个源文件，脚本对包里每个 exe 和 DLL 各运行一次
- 它只能看到静态链接的依赖。有两处需要在脚本里显式处理：崩溃报告功能在运行时动态
  加载 `exchndl.dll` 和 `mgwhelp.dll`，缺少它们时 Ardour 仍能运行，但崩溃报告不可用；
  JACK 后端在运行时动态加载 `libjack64.dll`，缺少它时 JACK 后端不可用

### VST3 头文件

VST3 头文件在仓库的 `libs/vst3/pluginterfaces/` 中，已经打过补丁，不需要运行
`tools/update_vst3.sh`。这个脚本会先删除仓库里的文件再从 Steinberg 的仓库重新下载，
而且在 MSYS2 下会因为路径里的 `C:` 被 rsync 当成主机名而失败。

## GitHub Actions

workflow 文件是 `.github/workflows/build-windows-msys2.yml`，在 `workflow/windows-build`
分支上手动触发。构建脚本和补丁取自触发时所在的分支，Ardour 源码取自输入的 ref。

输入：

- **ref（必填）**：官方 tag（例如 `9.11`）或 commit sha
- **tag_name（选填）**：要创建的 tag 名。不填时为 `<官方tag>-build.<n>`，`n` 取现有最大值加一

行为：

- ref 是官方 tag：构建成功后创建 tag，并自动创建 GitHub Release 附上 zip。Release 说明
  包含构建信息，以及自上一个官方 tag 以来的提交记录
- ref 是 commit sha：只把 zip 上传为 artifact，不创建 tag 和 Release

workflow 需要仓库的写权限（`contents: write`）才能创建 tag 和 Release。

## 许可

Ardour 以 GPL v2 授权。ASIO SDK 由 Steinberg 提供，有自己的许可条款，随
`portaudio-asio` 包链接进了 `libportaudio.dll`。随包分发的额外内容各自有各自的许可，
其中 Harrison 插件的一部分界面是商业授权。对外分发前请自行确认这些条款。
