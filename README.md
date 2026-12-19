# Luma · 轻屿

使用 SwiftUI 开发的 iPhone 本地体验应用，围绕愿望、来信朗读、日记与日常练习展开。

## 功能

- 问卷与本地文字模板组合来信，内置故事、三种朗读音色和背景声音。
- 播放进度、收藏与播放列表。
- 日记、愿景板、纪念记录与打卡。
- 照片与麦克风权限按相关操作使用，记录保存在设备应用目录。
- 提供界面演示和模拟会员流程。

## 当前边界

这是本地应用原型。来信由本地模板组合，不是在线大模型生成；登录、关联、订阅和支付流程为模拟，不开通真实订阅、不扣费。项目不是医疗或心理治疗工具。

内置故事的录音可随应用播放。新增内容的本地神经配音需要另行配置下面的 VoiceStudio 服务；服务只绑定 Mac 的 127.0.0.1，面向同一台 Mac 上的 iOS 模拟器。真机不能通过自己的 127.0.0.1 连接 Mac，不能把该服务描述为已支持真机远程配音。

## 在 Xcode 中运行

需要支持文件系统同步分组的 Xcode 16 或更新版本；应用最低系统为 iOS 17。

1. 打开 `Luma.xcodeproj`。
2. 选择 `Luma` scheme 和 iPhone 模拟器，运行。
3. 真机运行需要自己的开发团队和签名设置。仓库不含签名证书或个人团队配置。

也可以构建模拟器版本：

```sh
xcodebuild -project Luma.xcodeproj -scheme Luma -sdk iphonesimulator -configuration Debug -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
```

## 本地配音（可选）

`VoiceStudio/` 包含配音服务、批量录音工具及三种固定合成音色的节奏参考。大型模型权重与 Python 虚拟环境不随仓库上传。

需要 Apple Silicon Mac、兼容的 Python 环境，以及 `VoiceStudio/requirements.txt` 中的依赖。代码按本地模型目录加载，禁用运行时联网下载。将完整的 `mlx-community/Qwen3-TTS-12Hz-1.7B-CustomVoice-4bit` 模型下载到 `VoiceStudio/model/` 后，再启动服务：

```sh
python3 -m venv VoiceStudio/.venv
VoiceStudio/.venv/bin/python -m pip install -r VoiceStudio/requirements.txt
VoiceStudio/.venv/bin/python -B VoiceStudio/serve.py
```

依赖与模型须匹配本机环境。模型来源：https://huggingface.co/mlx-community/Qwen3-TTS-12Hz-1.7B-CustomVoice-4bit 。下载与使用模型时保留其上游许可证和说明；本仓库不重新分发模型权重。

## 测试与隐私

`UITests/` 包含界面测试；在 Xcode 中选择 iPhone 模拟器后运行 Test。测试以临时独立资料目录启动，不读取现有应用记录。完整音频测试耗时较长，配音相关流程还依赖可用的本地语音服务。

仓库仅包含应用源码、内置演示内容和配套工具，不包含用户日记、照片、录音、模型缓存、虚拟环境、构建产物或 Xcode 用户状态。应用运行后的记录保存在设备上；公开源码不等于提供云端备份或跨设备同步。
