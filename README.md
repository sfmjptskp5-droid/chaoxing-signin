# 超星学习通签到 iOS 版

基于 [cxOrz/chaoxing-signin](https://github.com/cxOrz/chaoxing-signin)（MIT 协议）
核心接口的 SwiftUI iOS 客户端，iOS 16+。接口地址、参数与密码 DES 加密
均对应原项目 `apps/server/src/`（`configs/api.ts`、`functions/*.ts`）。

## 功能

- 学习通账号密码登录（`passport2.chaoxing.com/fanyalogin`，密码 DES/ECB
  加密与原项目一致）；账号、密码与 cookie 存本机 Keychain，cookie
  过期自动重新登录
- **自动发现签到活动**：遍历全部课程（课程列表接口 + 每课活动列表
  接口），列出进行中的签到活动（判定与原项目一致：otherId 0~5、
  status=1、开始不超过 2 小时）
- 普通签到、手势签到、签到码签到（原项目三者走同一通用签到请求，
  界面可输入手势序列/签到码作记录）
- 位置签到（CoreLocation 当前经纬度 + 反查地址）
- 二维码签到（扫码或粘贴二维码内容，解析 `enc` 后提交）
- 拍照签到（从相册选照片，上传学习通云盘取得 objectId 后提交）
- 打开 App 自动检测并签到（普通/手势/签到码/位置；二维码与拍照
  发本地通知提醒手动完成），可在设置中开关
- 签到结果本地通知、签到历史记录
- BGAppRefreshTask 后台轮询（尽力而为，见“限制”）

## 构建

工程用 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 描述，不提交
`.xcodeproj`。

本地（需要 Mac + Xcode）：

```bash
cd ios
brew install xcodegen   # 如未安装
xcodegen generate
open ChaoxingSignin.xcodeproj
```

云端打包：仓库带 `.github/workflows/ios-build.yml`，在 GitHub Actions
里手动运行（workflow_dispatch），或向 `ios-app` 分支推送 `ios/**`
触发。macos runner 上无签名构建，产出 `ChaoxingSignin-unsigned.ipa`
作为 artifact 下载。

## 侧载

未签名 ipa 需自行签名安装，常用方式：

- **AltStore / SideStore**：用自己的 Apple ID 签名安装。免费 Apple ID
  签名有效期约 7 天，到期需重新续签（AltStore 可在同一 Wi-Fi 下
  自动续签）；付费开发者账号有效期 1 年。
- 有 Mac 时也可直接用 Xcode 真机运行（同样受免费 ID 7 天限制）。

## 限制（请先读）

- **后台不保证实时**：iOS 不允许 App 后台常驻网络连接，
  BGAppRefreshTask 的执行时机与频率完全由系统决定（间隔数十分钟到
  数小时，低电量或不常用时可能不执行）。它只是尽力轮询，不能替代
  原项目服务端常驻监听。最可靠的用法是上课时打开 App 自动检测。
- 二维码、拍照签到需要用户当场扫码/选照片，无法全自动。
- 本 App 为个人自用工具，自动签到功能基本不可能通过 App Store
  审核，请勿尝试上架；请遵守学校与平台规则，后果自负。
- 接口为学习通非公开接口，可能随平台调整失效；未用真实账号实测。

## 协议

原项目为 MIT 协议（Copyright (c) 2023 cxOrz），本 iOS 版作为其
衍生实现，同样遵循 MIT 协议，详见仓库根目录 `LICENSE`。
