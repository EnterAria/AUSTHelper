<p align="center">
  <img src="AppScope/resources/base/media/app_icon.png" alt="安理助手应用图标" width="88">
</p>

<h1 align="center">安理助手 · AUST Helper</h1>

<p align="center">
  <a href="https://github.com/EnterAria/AUSTHelper/releases"><img alt="下载安装包" src="https://img.shields.io/badge/下载-Releases-085496"></a>
  <img alt="HarmonyOS SDK 26" src="https://img.shields.io/badge/HarmonyOS-SDK%2026-1556b0">
  <a href="LICENSE"><img alt="MITNC-1.1" src="https://img.shields.io/badge/License-MITNC--1.1-6750a4"></a>
</p>

安理助手是面向安徽理工大学学生的第三方应用，提供 HarmonyOS、iOS 和 Android 原生客户端。三个平台使用同一套 Rust 代码计算加权绩点和教室连续空闲时段。打开首页就能看到正在上的课、下一节课的教室和最近一场考试。

## iPhone 安装与编译

支持 iOS 17 及以上版本，在 iOS 26 及以上版本使用系统液态玻璃样式。到 [Releases](https://github.com/EnterAria/AUSTHelper/releases) 下载 `AUSTHelper.ipa`，在电脑上用侧载工具和自己的 Apple 账号签名安装。带小组件的 `AUSTHelper-Widgets.ipa` 需要为主应用和扩展配置同一个 App Group。

已配置的安装包只需输入学号和教务密码。开启自动登录后，会话过期时应用会自动续登。第二课堂可以使用智慧共青团账号独立登录。

打包时准备好本机 [LocalJwConfig.ets](common/core/src/main/ets/LocalJwConfig.ets.example)，在仓库根目录运行 `python scripts/configure_mobile.py ios/build/AUSTHelper.ipa ios/build/release`，再签名安装。带小组件的包使用相同命令处理。配置会随成品包分发。未配置的源码构建可在手机上手动填写或导入配置。

在 Mac 上安装 Xcode 26 和 Rust 稳定版，运行 `rustup target add aarch64-apple-ios aarch64-apple-ios-sim`，打开 [AUSTHelper.xcodeproj](ios/AUSTHelper.xcodeproj)。Intel 模拟器另需 `x86_64-apple-ios`。真机调试时为两个目标选择开发团队，配置工程内的 `AUST_BUNDLE_ID` 和 `AUST_APP_GROUP`。Xcode 在构建时调用 Cargo 链接共享 Rust 静态库。

[iOS 工作流](.github/workflows/ios.yml) 运行 Rust 测试和 Swift 接口测试，编译真机包与模拟器应用。Mac 上执行 `bash ios/scripts/ci.sh` 可复现打包，产物位于 `ios/build/`。

## Android 安装与编译

支持 Android 8.0 及以上版本，使用 Kotlin、Jetpack Compose 和 Google Material 3。Android 12 及以上版本跟随系统动态配色，宽屏设备使用侧边导航。到 [Releases](https://github.com/EnterAria/AUSTHelper/releases) 下载已签名的 `AUSTHelper.apk`。已配置的安装包只需输入学号和教务密码，开启自动登录后会在会话过期时自动续登。

打包时准备好本机 [LocalJwConfig.ets](common/core/src/main/ets/LocalJwConfig.ets.example)，在仓库根目录运行 `python scripts/configure_mobile.py android/build/AUSTHelper-unsigned.apk android/build/release`，再对输出的 APK 签名。配置会随成品包分发。未配置的源码构建可在手机上手动填写或导入配置。

用 Android Studio 打开 [android](android) 目录。构建需要 JDK 17、Android SDK 36、NDK 28.2.13676358、CMake 3.22.1 和 Rust 稳定版。在仓库根目录运行下列命令，Windows 可使用 `gradlew.bat`。

```sh
rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
cd android
./gradlew testDebugUnitTest assembleDebug
```

[Android 工作流](.github/workflows/android.yml) 编译三个 ABI，验证 APK 对齐、模拟器界面、JNI 和离线缓存。Release 构建产出未签名 APK，发布时使用独立的 Android 应用签名密钥。更新已安装的应用时需要匹配原签名。

## 功能

| 场景 | 可以做什么 |
| --- | --- |
| 课程与考试 | 按周查看课表和作息时间，查看考试时间与地点，添加到系统日历，使用课程和考试桌面卡片 |
| 成绩与学业 | 按学期或课程名筛选成绩，查看筛选结果的学分与加权绩点，核对培养方案和学业进度 |
| 空教室 | 按日期、起止节次、教学楼和教室名称筛选，查看楼层、容量和连续空闲时段 |
| 第二课堂 | 查询分类学时和二课成绩，搜索活动、报名或取消报名，扫描管理员出示的二维码签到或签退 |

**加权绩点**按筛选范围内的课程学分加权计算。尚未发布绩点的课程只计入学分合计，已经发布的零绩点会参与加权。学业认定以教务系统为准。

## 账号和本地数据

- **教务系统**使用安徽理工大学教务账号。开启自动登录后，应用可在会话失效时使用本机安全存储中的凭据续登。同步失败时，课表和考试页可显示上次保存的数据。
- **第二课堂**使用智慧共青团的独立账号，学校已设为安徽理工大学。可在第二课堂中单独退出登录。
- **旧版课表服务**仅用于历史 EAMS 流程。日常使用可以将设置中的“课表爬虫地址”留空。

## 从源码构建 HarmonyOS 版

公开版提供未签名的 HAP 和 APP，安装到真机前请使用匹配应用标识和设备的证书及 Profile 对 HAP 签名。

准备 DevEco Studio、HarmonyOS 26.0.0 SDK（含 Native 工具链）、Rust 和 Cargo。下列命令在 PowerShell 中执行，需要能从 PATH 调用 Git、Rustup、OHPM 和 DevEco CLI。

### 1. 获取代码并准备本地配置

```powershell
git clone https://github.com/EnterAria/AUSTHelper.git
cd AUSTHelper
$cfg = 'common/core/src/main/ets/LocalJwConfig.ets'
if (!(Test-Path $cfg)) { Copy-Item "$cfg.example" $cfg }
```

公开分发时使用空白[配置模板](common/core/src/main/ets/LocalJwConfig.ets.example)。安装后在教务登录页填写获授权的接口密钥。开启自动登录后，系统安全存储会把密钥和密码保存在该设备上，关闭自动登录或退出账号时清除。若在本地 `LocalJwConfig.ets` 预设密钥，编译后的安装包将包含该配置。

### 2. 安装依赖并编译

```powershell
rustup target add aarch64-unknown-linux-ohos x86_64-unknown-linux-ohos
ohpm install
devecocli build --modules entry
```

CMake 会调用 Cargo 构建 ARM64 和 x86_64 静态库。默认未签名产物位于 `product/entry/build/default/outputs/default/entry-default-unsigned.hap`。

也可以在 DevEco Studio 打开仓库根目录，完成工程同步后运行 `entry`。真机调试前，在 **Project Structure → Signing Configs** 中配置自己的调试签名。提交改动前请检查 `build-profile.json5`，确保其中只包含可公开的构建设置。

### 3. 运行计算模块测试

在已配置原生链接器的开发终端中执行以下命令，覆盖绩点计算和教室连续空闲时段判断。

```powershell
cargo test --offline --locked --manifest-path product/entry/src/main/cpp/rust/Cargo.toml
```

## 源码导航

| 目录 | 职责 |
| --- | --- |
| [product/entry/src/main/ets](product/entry/src/main/ets) | ArkUI 页面、路由、桌面卡片和日历交互 |
| [product/entry/src/main/cpp](product/entry/src/main/cpp) | Rust 计算模块及 C++ Node-API 绑定 |
| [common/core](common/core) | 教务和第二课堂客户端、会话管理、系统安全存储与数据解析 |
| [common/preference](common/preference) | 本地偏好设置与数据快照 |
| [common/austlogger](common/austlogger) | 诊断日志与查看界面 |

## 来源与许可

本项目由社区独立开发，早期前端基于鱼Salmon 的 [HLJUHelper](https://gitcode.com/LiquidStudio/HLJUHelper) 改造。感谢原作者和历次贡献者。

- 本项目原创且有权授权的部分采用 [MIT + No Capture 1.1](LICENSE)（`MITNC-1.1`）。这是一份源码可见许可，允许符合条款的使用者修改、分发和商用。排除条款以许可证全文为准。
- HLJUHelper 原有 MIT 代码保留[原作者版权与 MIT 许可](LICENSES/mit.txt)。`common/core` 和 `common/preference` 按各模块声明沿用 [Apache-2.0](LICENSES/apache-2.0.txt)，由 SalmonLogger 改造的 `common/austlogger` 沿用 [GPL-3.0](LICENSES/gpl-3.0.txt)。再分发时请一并查阅所含模块的许可条款。
- 学校标识、平台名称和教务数据的权利归各自权利人所有。
