# C Music

基于 [LX Music 移动版](https://github.com/lyswhut/lx-music-mobile)（作者 lyswhut，Apache-2.0）二次开发的 iPhone 音乐播放器，简约液态玻璃风格。原 LICENSE 与署名保留不动。

改动：改名 C Music（bundle id `com.az.cmusic`）、新增「液态玻璃」默认主题、悬浮玻璃胶囊顶栏/播放栏、播放页大圆角封面。搜索/播放/歌单/音源逻辑未动。

构建：Codemagic 跑 `codemagic.yaml` 的 ios-unsigned 工作流，产出未签名 `CMusic.ipa`，用 LCSign 自签安装。
