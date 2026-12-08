# 更新日志

记录 DSH 日历的发布变更，最新在上。各版本完整发行说明见 `dist/notes-*.md`。

---

## [未发布 · 本地] CI 的 App 编译步骤修好了 — 2026-12-07（build 57）

**现象**：GitHub 上每条推送都有一条失败通知，失败的是 `编译 App（macOS 14 / 双架构）`
这一步，报 `App.swift:5677: error: value of type 'NSGlassEffectView' has no member
'effectIsInteractive'`。用例、发行包自检两个 job 一直是绿的，所以失败跟逻辑无关，只跟编译环境有关。

### 根因

`glass.effectIsInteractive = true` 被写成了 `if #available(macOS 27.0, *) { … }`。
**`#available` 只管运行期，编译期照样要求那个符号存在** —— `effectIsInteractive`
是 macOS 27 SDK 才引入的属性，CI 的 Xcode 带的是 macOS 26 SDK，编到这一行就是
「没有这个成员」，直接中止。

本机之前看不出来，是因为本机 Xcode 带的是 macOS 27.2 SDK，符号在，编得过。

### 改了什么

```swift
if #available(macOS 27.0, *),
   glass.responds(to: Selector(("setEffectIsInteractive:"))) {
    glass.setValue(true, forKey: "effectIsInteractive")
}
```

按 selector 探测 + KVC 赋值：旧 SDK 里没有这个符号也能编过去；到了真有这个属性的系统上，
行为和直接赋值一致。

### 验证

- **先在本机复现了 CI 的错误**：用 `MacOSX26.5.sdk` 编译，得到一模一样的
  `error: value of type 'NSGlassEffectView' has no member 'effectIsInteractive'`（exit 1）。
- 改后用同一套 SDK 编 `arm64` 与 `x86_64` 两个 target，都是 `EXIT=0 / 0 errors`，
  `lipo -create` 合成成功，`lipo -archs` 输出 `x86_64 arm64`。
- KVC 那条路径在 macOS 27.2 上实测可用：`responds(to: setEffectIsInteractive:)` 为 `true`，
  `setValue(true, forKey:)` 之后取值为 `1`。
- `npm run verify` 全绿（后端 21/21、界面 9/9、版本号 1.3.2 build 57）。
- 已装机 `~/Applications/DSH 日历.app`，`codesign --verify --strict` 通过。

### 未验证

GitHub 上的那次 CI 运行要等这笔推上去才会重跑，本文写的时候还没看到绿勾。

---

## [未发布 · 本地] 地点与时长之间夹着菜名时，地点不再丢 — 2026-12-07（build 56）

**现象**：「明天上午十点在图书馆吃半小时肯德基」整串被当成标题（标题变成
「在图书馆吃半小时肯德基」），地点是空的 —— 灯盘上地点那盏灯不亮。

### 改了什么

- `cal-mcp/src/nlp.mjs` 的 `parseInlinePlace()`：地点短语里先出现时长时，把地点边界收在时长之前，
  不再跨过时长把后面的菜名并进地点。
- 只在「时长前确实能找到地名词」时收窄，所以「明天上午十点在肯德基吃半小时早餐」
  地点仍然是「肯德基」、标题仍然是「吃早餐」。

### 验证

- `cal-mcp/parse-cases.mjs` 新增 3 条：2 条在旧代码上失败（`203/205 通过`，
  报 `title 期望「吃肯德基」实际「在图书馆吃半小时肯德基」`、`place 期望「图书馆」实际「undefined」`），
  新代码 `205/205 通过`；第 3 条是防收窄过头的回归守卫，改前改后都过。
- `npm run verify` 全绿（后端 21/21、界面 9/9、版本号 1.3.2 build 56）。
- 装到 `~/Applications/DSH 日历.app` 后，直接用包内 `engine/src/nlp.mjs` 跑
  「明天上午十点在图书馆吃半小时肯德基」→ `title=吃肯德基`、`location=图书馆`；
  `engine/VERSION` 为 `1.3.2-56`，下次启动会把后端重装到 `~/.local/share/dsh-cal`。

### 未验证

App 界面上的地点灯与 SYS 栏显示。解析结果已用 node 直接打印核对，灯盘属于 GUI 行为，
按 `AGENTS.md` 第 5 节只能人眼在窗口里确认。

---

## [未发布 · 本地] 窗口圆角对齐系统窗口 — 2026-12-07（build 55）

**用户反馈**：「感觉圆角做的不太好，没有阴影」；随后「阴影好像有点太重了，还是原来的好」。

### 现象

- **圆角**：`skeuo.html` 里 `.chrome` 自己画了 `border-radius:9px`，而系统窗口圆角实测约 15–16pt
  （截图 @2x，弧从内收 31px 收到 0）。两条弧不重合，弧内夹出一条月牙形金属，看着像双线、像切角。
- **阴影**：系统一直在画。活动窗口投影外扩 112px（每边），失焦窗口降到 46px ——
  macOS 按焦点给强弱，不是「没有阴影」，是截图时窗口刚失焦。

### 改了什么

- `.chrome` 的 `border-radius` 由 `9px 9px 0 0` 改为 `16px 16px 0 0`，网页弧与窗口弧重合成一条。
- 中途试过给窗口加一圈「外暗内亮」的框沿（`html:not(.liquid-bg) .app-window::before`），
  用户看过之后否决：「阴影好像有点太重了」。整段已撤回，窗口边界仍由金属面自带的 1px border 表现。

### 验证

- 活动窗口 `screencapture -l` 实测：边缘为 1pt 暗线 + 金属面，圆弧单层；改前弧内的月牙夹缝消失。
- `npm run verify` 全绿（后端 + 界面 9/9 + 版本 1.3.2 build 55）。

### 未验证

圆角 16px 与系统弧是否逐像素重合 —— 靠截图目测与像素扫描，没做逐点比对。

---

## [未发布 · 本地] 第一块木板上方的空当收紧 — 2026-12-06（build 54）

**用户反馈**：「第一块最上面间距感觉有点大，调整一下」。

### 现象

黄铜挂杆到第一块木板之间空着 32px，接近一块木板（54px）的三分之二高，
比板与板之间的间隙（28px）还大；第一块看起来像被吊在杆子下面很远，
和整串木板的节奏不成比例。

### 改了什么

- `.plank-area` 的 `padding-top` 由 32px 收到 18px。
- 绳子按 `offsetTop` 自适应重算，从杆后垂下来的那一小截仍然看得见，木板不会被读成「焊在杆上」。

### 验证

- 离屏 WKWebView 量 DOM（560×780，dpr=2）：挂杆底 → 第一块 slot 顶 **32px → 18px**；绳子随之重算，无断裂、无空洞。
- `npm run verify` 全绿（后端用例 + 界面 9/9 + 版本号一致 1.3.2 build 54）。
- 已装机 `~/Applications/DSH 日历.app`，`codesign --verify --strict` 通过。

### 未验证

真机观感。离屏只能给出数字，18px 是否「看着舒服」要人眼在 App 里确认。

---

## [未发布 · 本地] 拟物界面不再被拖成一片粉色高亮 — 2026-12-04（build 53）

**用户反馈**：录屏里整块界面糊上一层粉红横带，「这完全是 bug 吧」。

### 现象

在拟物界面上**任意位置按下鼠标拖动**（包括想拖窗口、想点绳子、手抖了一下），
整个页面的文字会被当成文档内容选中：`新建日程`、输入框里的提示文字、六盏指示灯、
`日程已读取`、每条日程的标题与日期，全部盖上一道粉色横带。松开鼠标后**不会自己消失**，
看起来就像界面材质被破坏了。粉色来自系统的强调色，所以换个人电脑颜色还不一样。

### 原因

`skeuo.html` 是一张完整网页，之前全页只有一处 `user-select:none`（某个按钮），
其余文字都可被选中。网页的默认行为就是「可选中」，而拟物界面是**界面**不是文档。

### 改了什么

- 页面根上禁止选择（`body` 加 `user-select:none`），拖拽不再产生选区。
- 输入框、多行文本框、可编辑区域显式放行（`user-select:text`），打字、光标、
  `⌘A` 全选删除都正常。
- 输入框内选中自己输入的文字时，底色改成与木绿屏协调的墨绿，不再用系统强调色。

### 验证

- 离线渲染对照：旧版执行「全选整页」后 `getSelection().length = 191`，截图里
  `新建日程` / 提示文字 / 六盏灯 / 日程标题全部出现高亮横带，与录屏位置一致（复现）。
- 新版执行同一段脚本：`getSelection().length = 0`，截图无任何高亮。
- 新版往输入框插入「明天下午三点在图书馆开会」并全选：选区长度 12、文字正常显示、
  高亮为墨绿，界面其余部分无高亮（输入能力未被误伤）。
- `npm run verify` 全绿，版本一致 1.3.2（build 53）。

### 副作用

界面上的文字（日程标题、日期）**不能再拖选复制**了。这是刻意的：拟物窗口是控件，
不是文档。若以后要支持「复制某条日程标题」，应在卡片上加按钮，而不是放开全页选择。

### 未验证

真机手感未验：需要真人按住拖动确认「拖窗口/拖绳子时不选字」，以及输入框里
`⌘A`、双击选词的真人操作。离屏渲染只能证明选区为空，不能代替鼠标手感。

---

## [未发布 · 本地] 删掉拟物版应用图标，两种外观共用原本那枚 — 2026-11-21（build 52）

**用户要求**：「这个拟物版的应用图标还是太丑了，直接砍掉吧，以后都用那个原本的图标就可以。」

### 做了什么（用户能看懂的现象）

- **切到全拟物外观时，Dock 图标不再变成那块木纹金属板**，始终是原本那枚
  Liquid Glass 图标（紫色底 + 白日历 + 橙色气泡）。
- 设置页里拨外观开关，现在只影响界面，不再顺带换图标。

### 删掉的

- `cal-app/make-skeuo-icon.sh`、`cal-app/web/icon-skeuo-1024.png`（图标源图）
- `App.swift` 里的 `applyAppIcon()` 及其两个调用点（启动、切外观）
- `build.sh` 里拟物图标的生成、`cp`、`install_file` 三处
- `ios/Shared/icon-skeuo-1024.png`：iOS 工程里也带了一份副本，没有任何代码引用，
  一并清掉（Xcode 工程与 `generate_xcodeproj.py` 的资源清单同步移除）

### 装过老版本的人要注意

旧装机的 `Contents/Resources/AppIconSkeuo.icns` 会被 `build.sh` 主动删掉。不删的话，
新包体的签名清单里没有这个文件，留着会让 `codesign -v` 判成「有未封条的额外资源」，
签名校验过不去。这一步是升级路径的一部分，不是顺手清理。

### 未验证

- 没有在真机上肉眼确认「切到拟物后 Dock 图标不变」；只验证了编译通过与
  `codesign -v` 通过。图标属于 GUI 行为，按 `AGENTS.md` 第 5 节只能人工核。

---

## [未发布 · 本地] 交接正文入库：AGENTS.md + `npm run verify` — 2026-11-16（build 51）

**动机**：这个项目一直是多个模型接力维护，但交接知识全在本机、且不入库的文件里——本地 `HANDOFF.md`（被 `.git/info/exclude` 排除）、整个 `.workbuddy/` 目录、`.git/hooks/pre-push`。换一个模型、换一台机器接手，等于从零开始：它读不到约定，拿到的远端还停在 `v1.3.1`。

### 新增

- **`AGENTS.md`**：任何模型（Claude Code / Codex / Cursor / WorkBuddy）自动感知的入口文件。含 7 条红线、代码地图与风险分级、修 bug 的固定动作（先让新用例在旧代码上失败）、并行认领规则、汇报格式、收尾三件事、发版流程。
- **`npm run verify`**（在 `cal-mcp/`）：`npm test` + `test:ui` + 版本号一致性，一条命令出基线。发行包构建时会被 `scripts/release-package-json.mjs` 摘掉（包里没有用例文件）。
- **`scripts/check-versions.mjs`**：`cal-mcp/package.json` ↔ `cal-app/Info.plist` ↔ `CHANGELOG.md` 三处版本一致性。把 package.json 故意改成 `9.9.9` 验证过——报 `版本号不一致` 且 `exit=1`。
- **`scripts/hooks/pre-push`**：推送守卫入库（此前只存在于 `.git/hooks/`），检查项从「工作区干净 + `npm test`」升级为「工作区干净 + `npm run verify`」。安装：`git config core.hooksPath scripts/hooks`。
- **`docs/decisions.md`**：10 条「刻意为之」的决策与被否决方案，含 D-01 解析器不接收时区参数、D-10 拟物改用 WKWebView 承载。
- **`docs/local-env.md`**：本机环境坑，已脱敏（只用 `$HOME` / 仓库根，不含用户名与绝对路径）。
- **`docs/inflight.md`**：认领表，并行改动前先占位。
- **`docs/gui-smoke-checklist.md`**：28 项人工冒烟清单（从 build 51 功能面重建；早期 43 项版本在迭代中丢失）。
- **README / README.en.md**：各加一节「参与开发 / Contributing」，指向上面这些文件。

### 复核后改掉的旧结论

两条来自旧交接文档的"坑"，实测已经不成立，写进新文件时改成了准确表述：

```
Bash grep 对 App.swift 静默返回空   → 实测 grep -c "func " App.swift 返回 265，正常
不要用 sed -i                     → 准确说法是"不要用 BSD 的 sed -i ''"；
                                    toybox 下 sed -i 's/x/y/' 可用（实测 exit=0）
```

### 验证

- `cd cal-mcp && npm run verify` → 全绿，`✓ 版本号一致：1.3.2（build 51）`，`exit=0`。
- 版本检查的失败路径单独验过（临时目录 `9.9.9` 副本，不碰真实仓库）。
- `node scripts/release-package-json.mjs` 干跑：发行包 scripts 只剩 `login doctor mcp test`，`verify` 未残留。
- **已验证**：`core.hooksPath` 装上后的第一次真实推送（51 笔）触发了守卫，输出 `[推送守卫] 通过：9/9 通过 ✓ 版本号一致：1.3.2（build 51）`，随后 `153077d..77a6617  main -> main`，远端与本地 `0 0`。
- **未验证**：`scripts/hooks/pre-push` 的一份全新 clone 安装流程（本机是直接 `git config core.hooksPath`，没走 clone）。

---

## [未发布 · 本地] 过去日程小盒子改成右缘抽屉 — 2026-11-15（build 51）

**用户要求**：「帮我把那个装一大堆的木板的盒子自动收起到右下角的右侧边缘，只留一个边边，鼠标过去的时候自动弹出来盒子」。旧行为是盒子常驻右下角（`right:24px`、完整 188px 宽），要点一下盖子才摊开列表。

### 旧代码先失败

```
静态契约   1/9 通过，8 条失败（无收起位移 / 无感应区 / 无自动开合 / 还留着 click toggle…）
真机定量   build 50 装机：idle visible=188 open=false；shown 仍 open=false、visible=188，FAIL 6 条
```

### 改法

- `.memory-box` 从 `right:24px` 常驻改成 `right:0` + `transform:translateX(calc(100% - 14px))`：整只滑出窗口右侧，只留 14px 木边；`.open` 时 `translateX(0)` 滑回，`transition:transform .36s` 平滑弹出。
- `right:0` 是刻意的：展开后右边缘贴窗口边，鼠标不会落在盒子右缘之外立刻触发 `mouseleave`，避免「刚滑出就收起」来回抖。
- `::before` 透明感应区往屏幕内伸 28px（并向上盖住盖子），不用精确瞄准 14px 的边；`::after` 黄铜竖线作把手，展开后淡出。
- JS：`mouseenter → dshMemorySet(true)`（挂 `.open` 并置 hover）、`mouseleave → dshMemorySet(false)`，自动滑出并摊开列表、移开自动收起；删掉原来的 `click → classList.toggle('open')`，否则鼠标还在盒子上点一下会把刚弹出的盒子关掉。`window.dshMemorySet` 供离屏自检注入。
- 内层滚动契约不变：`dshScroll` 仍只在 `dshMemoryHover && .open` 时把滚轮喂给 `.memory-list`。`skeuo.html` 之外（`App.swift` / 后端 / `dist/`）一行未动。

### 验证

- 新增静态契约 9 条 + 真机定量脚本 `cal-app/tests/memory-peek-runtime.sh`（`--snapshot` 的 JS/EVAL 通道），挂进 `test:ui` 与 `test:memory-peek`。
- 改后真机读数：
```
idle   {"left":746,"visible":14,"open":false,"hit":"memoryBox"}
shown  {"left":572,"visible":188,"open":true,"hitEdge":"memoryBox"}
hidden {"left":746,"visible":14,"open":false}
✓ 右缘抽屉 PASS：默认只露窄边、悬停自动弹出、移开自动收起
```
- 收起态 / 展开态各拍一张主界面快照，**亲眼核过**：收起时右下角只剩一条窄木边、不挡木板；展开时完整木盒滑出、盒盖打开、8 条过去日程小木板清晰可见、没被右边缘裁掉。
- 三时区 `npm test` 全绿（含 396 条蓝本）；`test:ui` 10/10 + 13/13 + 12/12 + 8/8 + 9/9 + 9/9；小盒子内层滚动运行时 PASS（`top:120, pageY:0`）；木板按钮运行时 PASS（`delCssRight:"62px"` 未变）；像素回归 `0.081 / 0.413 / 0.765` PASS；页面 JS 语法通过。装机 `1.3.2 / build 51`、`VERSION=1.3.2-51`、`codesign --deep --strict`、`x86_64 arm64`、包内 HTML sha256 `03252597…` 与源码一致。
- 运行时脚本自身两个坑：WKWebView 会静默吞掉注入 JS 的语法/运行错误，测量改在 EVAL 里用 IIFE 一次求值返回 JSON；「鼠标还在盒子上」要用 `closest('#memoryBox')` 归一化，命中 `mb-body` / `mbCount` 等子元素也算，否则会把正常状态误判成 mouseleave。
- **未验证**：真机上真实鼠标滑过右缘的手感、以及在盒子上滚动时的实际阻尼（离屏自检只能注入事件与量几何）。

### 发布状态

本地 58 笔未推送，最新已发布 tag 仍是 `v1.3.1`；未 push、未打 tag、未发 Release，`dist/` 未动。回滚：`zsh rollback/switch.sh 50`；旧进程必须 ⌘Q 完全退出再重开。

---

## [未发布 · 本地] 设置页补上云端 API 配置入口 — 2026-11-15（build 50）

**用户反馈**：「你说现在可以配置云端 api，但是我没看到配置入口啊」。核对后确认上一轮口径失实：build 47 的「云端 API 配置入口」是**命令行** `dsh-cal llm --setup --key -`；App 的「设置…」里只有一个「标签识别」开关 + 一行状态，`App.swift` 注释、`README.md:268` 和 `cloud-llm-cases.mjs` 的一条用例都把「设置页不碰密钥」写成了规格。加上本机 `provider=ollama`、钥匙串无密钥，状态行显示「本地 ollama · qwen3:8b」，界面上连「云端还缺密钥」的提示都不会出现。用户选定「补图形入口」。

### 旧代码先失败

```
新契约     1/8 通过，7 条失败（缺 buildCloudSection / stdin 通道 / 三个动作 / 清空密钥框…）
规格升级   20/21 通过，1 条失败 ← The input did not match /"--key", "-"/
一致性     8/9 通过，1 条失败 ← 状态行还在叫用户去终端配密钥
```

### 改法

- `App.swift` 设置页（仅 `showsAppearance`，首次连接页不动）新增「云端 API」区：端点 / 模型输入框、`NSSecureTextField` 密钥框，以及「保存云端配置 / 清除密钥 / 切回本地 ollama」。设置页高度 574 → 694pt，账号区整体上移，底部外观开关保持原位不动。
- `Engine.callSync/call` 新增 `stdin` 通道：密钥写成一行管道输入后立刻 `closeFile()`（不关会让 Node 的 readline 等不到 EOF）。保存走 `llm --setup --provider openai --base-url … --model … --key - --json`，密钥**不在 argv 里**；调试日志只打印 args。密钥框永不回填，保存 / 清除 / 切回后立刻清空，只在占位符上提示「已存钥匙串」。
- `--status` 预填端点与模型；清除走 `--clear-key`；切回本地会把端点 / 模型一并恢复成默认 `http://127.0.0.1:11434` / `qwen3:8b`，避免云端 baseUrl 残留。
- 收尾一致性：缺密钥的状态提示从「终端跑 `dsh-cal llm --setup --key -`」改成指向上方输入框；保存回调按后端 `hasKey` 分两种提示，没填密钥时如实说「端点 / 模型已保存，但云端暂不可用」，不再一律报「已保存」。
- 规格升级（不是改测试迁就代码）：`cloud-llm-cases.mjs` 那条「设置页不碰密钥」改为「只经 stdin 进钥匙串，不进 argv / 不回填 / 不落盘」；新增 `cal-app/tests/cloud-config-cases.mjs` 8 条静态契约并挂进 `test:ui`。`README.md` 同步改口径。
- `skeuo.html`、`dist/`、后端 `cli.mjs` / `src/*.mjs` 一行未动。

### 验证

- 把仓库里**原样抽取**的 `Engine`（含 `EngineError`）编译成探针，临时 HOME + 假 `security` + argv 记录脚本，真跑一次 `llm --setup --key -`：
```
PROBE_RESULT ["ok": 1, "hasKey": 1, "provider": openai, ...]
RUN llm | --setup | --provider | openai | --base-url | ... | --key | - | --json
✓ 密钥经 stdin 进了钥匙串   ✓ 子进程 argv 里没有密钥
✓ 调试日志里没有密钥        ✓ config.json 里没有密钥
新进程 --status：{"ok":true,...,"hasKey":true}
```
- `swiftc -typecheck` exit=0（仅既有 `CGWindowListCreateImage` 弃用警告）；三时区 `npm test` 全绿（含 396 条蓝本、云端 21/21）；`test:ui` 10/10 + 13/13 + 12/12 + 8/8 + 新增 9/9；像素回归 `0.097 / 0.420 / 0.765` PASS；全部 JS `node --check` 通过。
- `--snapshot` + `DSH_CAL_FORCE_SETUP=settings` 在 `skeuo=0/1` 两种外观各拍一张设置页，**亲眼核过**：配置区、三个输入框、三个按钮完整可见，无裁切 / 重叠；`--dump-view` 显示 `NSSecureTextField 288,318 248x24`，两种外观控件数一致（54/54）。
- 装机 `1.3.2 / build 50`，`VERSION=1.3.2-50`，`codesign -v --deep --strict` 通过，`x86_64 arm64`，包内 HTML sha256 `d2615818…` 与源码一致。
- **未验证**：真机上手动输入密钥、点击三个按钮的交互，以及真实云端端点连通性。快照只证明控件渲染出来了，不等于交互已验证；真实 config / 钥匙串全程没被写入（探针用临时 HOME 与假钥匙串）。

### 发布状态

本地 54 笔未推送，最新已发布 tag 仍是 `v1.3.1`；未 push、未打 tag、未发 Release，`dist/` 未动。回滚：`zsh rollback/switch.sh 49`；旧进程必须 ⌘Q 完全退出再重开。

---

## [未发布 · 本地] 删除键恢复原位，只把编辑键放到左边 — 2026-11-15（build 49）

**用户纠正**：「没叫你动删除键的位置啊，删除键位置不变，编辑键放在其左侧」。上一轮（build 48）把 `.del` 从 `62px` 挪到了 `40px`、还加了 `z-index`，属于自行扩大范围，本轮**全部回退**。

### 旧代码先失败

```
静态契约   6/8，两条失败正是「del.right=40px（应为 62）」与「.del 多了 z-index」
真机定量   连跑 3 次稳定 FAIL：delCssRight="40px"（应为 62px）
```

### 改法

- `.del` 规则**整体恢复成 build 47 逐字原文**：`right:62px`、无 z-index、无额外注释。用 `git show 4d91f9b:cal-app/web/skeuo.html` 导出该规则块做 `diff`，零输出。
- **只改 `.edit` 的 right**：`62px → 82px`。删除键占距右 62~78，编辑键占 82~104，中间留 4px；标签文字右边界 `100+6=106`，编辑键最左 104 还差 2px，不压「学习」。DOM 顺序 edit 在前，Tab 顺序与视觉一致。
- 删除键回到 62px 后自然避开黄铜孔（占距右约 24~48），build 48 为遮挡问题加的 `z-index:4` 不再需要，一并撤掉。

### 验证

- 静态契约 **8/8**（新增两条把「删除键不许动」固化：right 必须 62px、规则里不许出现 z-index）；真机定量 **PASS**：`delCssRight=62px / editCssRight=82px`、`edit 中心 651.0 < del 中心 674.0`、`editRight 662.06 < delX 665.96`、`hitEdit='edit' / hitDel='del'`、`delInset=62.10px` 与 build 47 基线一致。
- 自检放大图亲眼确认 `学习 → ✎ → × → 黄铜孔`，两个按钮完整可见、有空隙、标签没被压。
- 三时区 `npm test` 全绿（含 396 条蓝本）、`test:ui` 10/10 + 13/13 + 12/12 + 8/8、像素回归 `0.061/0.417/0.765` PASS、小盒子运行时 PASS、JS 语法通过。
- 装机 `1.3.2-49`，`codesign --deep --strict`、`x86_64 arm64`，包内 HTML sha256 `d2615818…` 与源码一致。

用例自身也修了两个稳定性问题：运行时脚本必须冻结 `window.dshRender`（否则原生随后推状态会重建演示木板，`elementFromPoint` 命中黄铜杆 `.rail`）；「删除键没动」改用 `getComputedStyle().right` 而非几何坐标（木板摆动会让 rect 漂移 2px 以上）。自检快照点亮编辑键还需 `transition:none!important`，否则离屏渲染停在 opacity 过渡起始帧。

### 发布状态

本地 **41 笔**未推送，最新已发布 tag 仍是 `v1.3.1`。push / 打 tag / 发 Release 仍由所有者执行，本轮未动 `dist/`。回滚：`rollback/switch.sh 48`（回到被纠正的版本）或 `47`（回到删除键原位、编辑仍在右的版本）；旧进程要 ⌘Q 完全退出再重开。

---

## [未发布 · 本地] 木板上「改」挪到「×」左边 — 2026-11-14（build 48）

> ⚠️ **本版做法已被用户纠正并回退，请勿照此实现**，见上方 build 49。
> 用户原话：「没叫你动删除键的位置啊，删除键位置不变，编辑键放在其左侧」。
> 本段保留仅为让本地历史真实可查，不代表当前代码。

**用户反馈**：「那个木板上的编辑按钮应该放在删除的左边」。

### 先量再改

两个按钮都是 `position:absolute`，DOM 顺序不决定视觉左右，真正决定的是 `right` 值（越大越靠左）。build 47 是 `.del` = `62px` / `.edit` = `40px`，所以显示成「× 在左、✎ 在右」。

旧代码失败证据：

```
静态契约   4/6 通过、2 条失败（编辑在删除右边；两块间距不足）
真机定量   edit 中心 687.8 / del 中心 669.0，
          editX=675.3 < delRight=678.0  →  两块实际叠了约 2.7px
```

### 改了什么

- 交换两处 `right`：`.del` `62→40`、`.edit` `40→62`。编辑在左、删除在最右，中间留 6px；`edit` 左边界 `W-84` 仍在 `.txt` 右内边距 `100px` 之内，不压「学习」标签。DOM 顺序本来就是 edit 在前，Tab 顺序现在与视觉一致。
- **交换后快照暴露第二个真问题**：删除按钮右半被右侧黄铜孔 `.grommet`（`z-index:2`）盖住，`elementFromPoint` 命中 `grommet r` 而不是 `del` —— 看得见却点不着。给 `.del` 补 `z-index:4`（与 `.edit` 一致）。重拍放大图确认 `学习 → ✎ → × → 铜环` 两个按钮都完整可见。

### 验证

- 新增 `cal-app/tests/plank-buttons-cases.mjs`（7 条静态契约）与 `plank-buttons-runtime.sh`（真机读矩形 + 命中类名）。用例自身修过两处假失败：selector 带 `{` 会解析到下一条规则、`indexOf` 命中注释里的选择器文字，现改为「行首 + 选择器 + `{`」精确匹配。
- 静态 **7/7**；真机定量 **PASS**：`edit 中心 671.0 < del 中心 696.0`、`editRight 682.05 < delX 687.96`、`hitEdit='edit' / hitDel='del'`。
- 三时区 `npm test` 全绿（含 396 条蓝本）、`test:ui` 10/10 + 13/13 + 12/12 + 7/7、像素回归 `0.023/0.407/0.765` PASS、小盒子运行时 PASS、JS 语法通过。
- 装机 `1.3.2-48`，`codesign --deep --strict`、`x86_64 arm64`，包内 HTML sha256 `f090ae59…` 与源码一致。

### 发布状态

本地 **38 笔**未推送，最新已发布 tag 仍是 `v1.3.1`。push / 打 tag / 发 Release 仍由所有者执行，本轮未动 `dist/`。回滚见 `rollback/switch.sh 47`；旧进程要 ⌘Q 完全退出再重开。

---

## [未发布 · 本地] 没装本地模型也能识别标签：云端 API 可用 + 密钥进钥匙串 — 2026-11-14（build 47）

**用户选型**：无模型时的自动标签 → 接云端模型 API；词典/模型都没命中时 → 回落默认日历，不猜。

### 先纠正一个判断

排查时确认 `src/llm.mjs` 的 `callOpenAI` / `openai` provider **早就实现**，`inferCalendarTag` 也走这条分支。所以这轮不是「新写云端接入」，而是补上真正的两个缺口：

1. `dsh-cal llm` 只有 `--on/--off/--warm`，**没有设置 provider / baseUrl / model / apiKey 的入口**——想用云端只能手工改 `config.json`；
2. `apiKey` **明文存在 `config.json` 里**，而项目明明已有钥匙串机制（CalDAV 密码就走那儿）。

顺带实测：本机 ollama 当前连不上（`Connection refused`），四句话预览的 `calendar` 全是 `null` —— 也就是说自动标签此刻在作者自己电脑上就没在工作。这不是「给别人加功能」，是补当前就存在的缺口。

### 做了什么

- **配置入口**：`dsh-cal llm --setup / --provider / --base-url / --model / --timeout / --key / --clear-key`，另加轻量 `--status`（只读配置与「有没有密钥」，刻意不发网络探测）。
- **密钥安全**：密钥只进系统钥匙串（service `dsh-cal`，account `llm-api-key`），`config.json` 里从此没有 `apiKey`；`--setup` 会擦掉老配置里遗留的明文。`DSH_CAL_LLM_KEY` 供 CI / 无头场景。写回配置的 `writeLlmConfig()` 一律剔除密钥，避免刚从钥匙串读出来的值又明文落盘。
- **不进 shell history**：`--key -` 从标准输入读一行，交互终端下不回显；密钥不会出现在命令行参数里（写入钥匙串那一下仍是 `security` 的固有窗口，与 CalDAV 密码相同，见 README）。
- **设置页**：新增「标签识别」开关 + 状态说明，开关走 `--on/--off`（失败弹回）、状态走 `--status`；**刻意不放密钥输入框**，密钥只在终端配。状态栏在云端模式显示「云端标签识别」，不再错误地一直显示「模型预热中」。
- **失败口径不变**：断网、超时、密钥失效、模型吐库外标签，一律安静回落默认日历，不猜、不弹错、不阻塞写入；显式 `#标签` 仍最高优先级。闭集约束在 `calendar-policy.mjs`，与「谁来猜」完全解耦，一行未动。

### 旧代码先失败 / 改后

```
build 46：cloud-llm-cases.mjs  5/14 通过，9 条失败
build 47：21/21 通过；三时区 npm test 全绿（含 396 条蓝本）
```

假云端与 `inferCalendarTag` 必须跑在**同一进程**：沙箱会掐掉子进程发往父进程本地服务的 `fetch`。用例还修了三处自身的假通过：`async` 断言传给同步 `check`、测试环境变量盖过假钥匙串、`--setup` 里读到缓存旧密钥。隐藏输入端到端用 PATH 前置的假 `security` 验证，**实测用户真实 `config.json` 与钥匙串条目均未被改动**。

自检快照亲眼核过设置页：新行与账号表单、「立即补发」、外观区互不重叠；第一版开关按内存 `modelEnabled` 画成「关」而 CLI 报 `enabled=true`，已改成刷新状态时同步到 `--status` 的真实值。

### 验证

- `cloud-llm-cases.mjs` 21/21、`test:ui` 12/12、视觉契约 10/10、接线 13/13；像素回归 `0.076 / 0.410 / 0.765` PASS；小盒子运行时定量 `top=120 / sh=668>ch=219 / pageY=0` PASS。
- 三时区 `npm test` 全绿；JS 语法、Swift typecheck 通过；装机 `1.3.2-47`，`codesign --deep --strict`、`x86_64 arm64`，包内 `cli.mjs / store.mjs / llm.mjs` 与源码 sha256 一致，包内 HTML `bc30e57e…` 未变。
- 装机版引擎实测 `llm --status --json` 返回结构化状态；发行包内 `package.json` 只留 `login / doctor / mcp` 与安全占位 `test`。

### 还没验证的 / 刻意不做

真机上云端端点握手（不同厂商 `/models` 支持不一）、把原句发往第三方后的实际标签质量、钥匙串首次访问是否弹授权、**以及用户自己的云端密钥**都要本人试；用例里的密钥全是假的，未联任何真实服务。设置页只有开关没有密钥输入框是产品决策，不是遗漏。标签判不准时不猜、钥匙串 ACL 过宽（`security` 命令行读取）是已知且写进 README 的既有取舍。

### 发布状态

本地 **35 笔**未推送，最新已发布 tag 仍是 `v1.3.1`。push / 打 tag / 发 Release 仍由所有者执行，本轮未动 `dist/`。

```bash
git push origin main
git tag -a v1.3.2 -m "v1.3.2" && git push origin v1.3.2
# 之后再由 make-release.sh 出 dmg/zip，别动已发布 tag
```

---

## [未发布 · 本地] 过去日程小盒子内部能上下滑动了 — 2026-11-14（build 46）

用户反馈原话：「按了那个盒子内部不能上下滑动」。

### 根因

原生 `installScrollForwarder()` 为绕开 WKWebView 主滚动视图吞滚轮的老问题，
把窗口里**所有** `scrollWheel` 事件吞掉（`return nil`），合批后只调
`window.dshScroll(dy)`；而 `dshScroll` 只滚 `window`，从来不碰
`.memory-list.scrollTop`。于是鼠标放在展开的木盒上滑动，动的是整页木板，
盒子内部纹丝不动——CSS 里的 `overflow:auto` 根本收不到滚轮事件。

### 旧代码先失败

- `cal-app/tests/memory-scroll-cases.mjs`：**2/11 通过、9 条失败**（缺内层分支、
  hover 判断、滚动链隔离、可见滚条、自检通道）。
- `cal-app/tests/memory-scroll-runtime.sh`：**exit=1**，拿不到自检读数。

写用例时又踩了三个用例自身的坑并当场修掉：`/return/` 匹配到函数开头的参数校验、
`::-webkit-scrollbar` 匹配到 `html,body` 的隐藏规则（两处假通过）；
macOS `mktemp` 不认「`XXXXXX` 后面还带 `.png` 后缀」，改用临时目录。

### 修法

1. `dshScroll` 先判断「鼠标停在展开的盒子上」，把 `dy` 手动喂给
   `memoryList.scrollTop`；滚到边界就停住，不把剩余量传给整页，也不与整页叠加成双倍。
   盒子收起时滚轮照旧回整页（静态契约里专门有一条防「修过头」）。
2. 悬停态由 `memoryBox` 的 `mouseenter/mouseleave` 维护，放在 `window.dshMemoryHover`
   上，离屏自检可显式注入（自检进程没有真鼠标）。
3. `.memory-list` 加 `overscroll-behavior:contain` 挡住拖滚条时的滚动链，
   显式 `scrollbar-width:thin` 与专属木色滚条——`html/body` 为拟物观感把滚动条全藏了，
   用户看不出这里能滑、能拖。
4. `App.swift` 的 `--snapshot` 自检通道新增 `DSH_CAL_SNAP_EVAL`：注入 JS 之后
   再求一次值，把 DOM 读数打到 stderr。滚动从此可定量复跑，不必靠眼睛猜图。

### 验证

- 静态契约 **12/12**；真机定量 `EVAL {"top":120,"sh":668,"ch":219,"pageY":0,
  "hover":true,"open":true}` → **PASS**（内容溢出、内层滚了、整页没动）。
- 自检快照亲眼核过滚到中段：盒子里显示的是第 8～14 件事，不是开头几条。
- 三时区 `npm test` 全绿（含 396 条蓝本）；视觉契约 10/10、接线 13/13、
  像素回归 `0.052 / 0.408 / 0.765` **PASS**；JS 语法、Swift typecheck 通过。
- 装机 `1.3.2 / build 46`、`VERSION=1.3.2-46`，`codesign --deep --strict` 通过、
  `x86_64 arm64`、包内 HTML sha256 `bc30e57e…` 一致。
- 常跑链：`test:ui` 加入静态契约，新增 `test:memory-scroll` 一键跑静态 + 真机；
  发行包内 `package.json` 已核对不含缺失测试脚本。
- 回滚资产补到 `src-build46`，`switch.sh` 支持 **34…46**，演练 46→45→46 全过，
  装机包未触碰。

### 还没验证 / 状态

- 离屏快照里滚动条不明显（macOS 的 overlay 滚条可能只在滚动瞬间出现）：
  **真机滚动时滚条是否看得见、触控板两指滑动的手感**要你亲自确认。
- 偏好已恢复 `liquidBackdrop=0` / `glassStrength=1`，**旧 App 进程要 ⌘Q 完全退出再重开**
  才是 build 46。退回：`zsh rollback/switch.sh 45`。
- 本地领先 `origin/main` **31 笔**（含本笔 CHANGELOG 提交），最新已发布 tag 仍是 `v1.3.1`。
  **没 push、没打 tag、没发 Release、`dist/` 没动**；push / tag / Release 由所有者执行：
  `git push origin main` → `git tag v1.3.2 && git push origin v1.3.2` → 发 Release。

---

## [未发布 · 本地] 先 debug 旧示例、再补新版本示例 — 2026-11-14（build 45）

所有者指令：「做完以后你先自己 debug，把数据库里面的示例先跑一遍，然后再增加新版本的示例。」
本轮**没有新增功能**，只做回归、修 bug、补示例与常跑链。

### 第 1 步：旧示例先跑一遍（基线）

三时区 `npm test` 全绿（202 / 39 / 13 / 31 / 20 / 67 / **386**），`--audit` 可疑 **0/386**；
build 44 新增的 4 组用例 `3/3`、`9/9`、`9/9`、`8/8`。本地模型未启动，
`calendar-model-cases` 的 36 条属性用例跳过（确定性闭集断言仍跑过），如实标注。

### 第 2 步：自己 debug，抓到会写错日历的真 bug

端到端实测（CLI `parse`，不是纸面推演）：

| 输入 | build 44 实际结果 | 问题 |
|---|---|---|
| `买中秋月饼` | 2027-09-15 全天「买月饼」 | 买东西被当成定日子 |
| `看春节联欢晚会` | 2027-02-06 全天「看联欢晚会」 | 同上 |
| `明天去圣诞市集` | 标题混进 `2026年12月25日` | 已有「明天」还硬塞日期 |
| `今年中秋聚餐` | **2027**-09-15，标题残留「今年」 | 用户说今年，系统给明年 |
| `去年中秋聚会` | 2027-09-15 | 完全无视「去年」 |
| `2031年中秋吃饭` | 2027-09-15，标题残留 `2031年` | 无视显式年份 |
| `中秋和国庆之间交作业` | 只替换第一个，留下「和国庆之间」 | 半句残渣 |

另外抓到两处**用例自身**的假通过：
1. `holiday-cases.mjs` 把 `async` 断言传给同步 `check`，断言失败变成 rejected Promise
   被静默吞掉；UTC 下真实结果是 `2027-09-14T20:00:00.000Z`，用例写的却是 `T12:00:00.000Z`，
   照样报 9/9 通过。
2. 新写的防护用例第一版拿 `2027-09-15` 去匹配 UTC ISO（+08 的全天写成
   `2027-09-14T16:00Z`），两条端到端断言也是假通过；改成判年份后才暴露。

### 修法（`src/holidays.mjs`）

- 节日词**只有承担日期角色**才替换：后面须是修饰符 / 时间词 / 标点 / 句尾 / 「那天要做的事」，
  且前面不许紧挨「买 / 看 / 去」这类动词（那是「中秋月饼」不是日期）。
  放过比悄悄改错日期安全。
- 一句里出现两个节日词 → 整句不替换，不留半句残渣。
- 「去年 / 今年 / 明年 / 后年 / `YYYY年`」一起吃掉并只查那一年；表里没有该年就
  **明确报错**（`{ok:false,error}`，CLI 已验证不是崩溃堆栈），不退回「下一个还没到的节日」。
- 真正的日期表达（`中秋前一天晚上八点吃饭`、`国庆后第一个工作日交材料`）行为不变。
- `holiday-cases.mjs` 固定 `TZ=Asia/Shanghai`、静态引入解析器、`check` 一律拒绝 Promise。

旧代码失败证据：`holiday-guard-cases.mjs` **5/20 通过、15 条失败**；改后 **20/20**，三时区全绿。

### 第 3 步：增加新版本示例，并让它们「每次更新都跑一遍」

- 语料库 **386 → 396 条**。runner 新增可选第三项 `'full'`：先跑节日替换 +
  固定假词典的常用地点，再交给 `parseEvent`（这两层刻意放在解析层之外，旧蓝本覆盖不到）。
  地点词典写死在 runner 里，**绝不读用户真实 `config.json`**，蓝本在任何机器上一致。
- 新增 10 条：`中秋前一天晚上八点吃饭`、`明年春节回老家`、`今年中秋聚餐`、
  `2027年中秋吃饭`、`明天晚上图书馆复习第三章` 等，分组「回归·节日」「回归·常用地点」。
- **旧 386 行零改动**：改完 runner 后 `--show` 前 386 行与快照 `diff` 无输出；
  `--record` 闸门放行（只追加），固化后 396 条完全一致，`--audit` 可疑 **0/396**。
  闸门负向演练：故意在 CORPUS 中间插一条再 `--record`，被拦下
  「已有 395 条蓝本输出变了」`exit=1`，恢复后仍 396 条一致。
- `npm test` 链新增 `mcp-tools / occurrence / holiday / holiday-guard / places` 五组用例；
  另加 `test:features`、`test:ui`、`test:pixel` 一键入口。
  `release-package-json.mjs` 摘掉所有 `test*`，发行包内 `package.json` 已核对只剩
  `login / doctor / mcp` 与安全占位 `test`。

### 验证

三时区完整 `npm test` 全绿（含 396 条蓝本）；`test:features` 3/3、9/9、9/9、20/20、8/8；
`test:ui` 视觉契约 10/10、接线 13/13；像素回归上半部 `0.044 / 0.408 / 0.765` **PASS**。
装机 `1.3.2 / build 45`、`VERSION=1.3.2-45`，`codesign --deep --strict` 通过、
`x86_64 arm64`、包内 HTML sha256 `a8343629…` 一致、包内 engine 含修复后的 `holidays.mjs`。
**用装机版引擎**（用户实际跑的那份）重跑过 4 条关键句，结果正确。
回滚资产补到 `src-build45`，`switch.sh` 支持 **34…45**，演练 45→44→45 全过，装机包未触碰。

### 还没验证 / 状态

- 真机上「今年中秋」落到过去日期、`2031年中秋` 的报错提示在 App 界面里的观感，
  需人工确认；原生玻璃合成层离屏拍不到。
- 已知限制（刻意保留）：常用地点只认词典里已有的词，动作词白名单偏窄，
  长句里遇到未收录动词会保守地把地点留在标题里，不会瞎剥。工作日只跳周末，不猜法定调休。
- 偏好已恢复 `liquidBackdrop=0` / `glassStrength=1`，**旧 App 进程要 ⌘Q 完全退出再重开**
  才是 build 45。退回：`zsh rollback/switch.sh 44`。
- 本地领先 `origin/main` **28 笔**（含本笔 CHANGELOG 提交），最新已发布 tag 仍是 `v1.3.1`。
  **没 push、没打 tag、没发 Release、`dist/` 没动**；push / tag / Release 由所有者执行：
  `git push origin main` → `git tag v1.3.2 && git push origin v1.3.2` → 发 Release。

---

## [未发布 · 本地] 能改能查、过去日程小盒子 — 2026-11-14（build 44）

所有者点单：第一档 1 / 3 / 4 / 5、第三档 1 / 2，再加「把过去的木板叠进小盒子」。
**木板本身保持不透明**（`.plank` 一行未动）。

### 做了什么（大白话）

| # | 功能 | 落地 |
|---|---|---|
| 1-4 | 别的 AI 也能改日程 | MCP 新增 `calendar_update_event`（必填 uid），`mcp-tools-cases` 3/3 |
| 1-5 | 只删 / 只改这一次 | `EXDATE` 排除该次（不删系列），「只改」= 排除 + 按新时间另建一条；`occurrence-cases` 9/9 |
| 3-1 | 认识节假日与农历 | 纯离线查表 2026–2028，「中秋前一天」「国庆后第一个工作日」；`holiday-cases` 9/9 |
| 3-2 | 记住常去的地方 | 最近 20 个地点存进配置，长句没介词也能剥出来；`places-cases` 8/8 |
| 1-1 | 点木板直接改 | 木板加「改」铜钮，编辑卡填回标题/起止/地点，保存走 `update` |
| 1-3 | 断网小本本看得见 | 设置页显示待同步 / 死信条数 + 「立即补发」 |
| 新 | 过去日程小盒子 | 右下角拟物木匣，收起叠三块小木板，点开摊开成一条条实木小板，列出过去 30 天 |

删除确认卡拆成「只删这一次 / 删掉这一条」，**只有重复日程**才显示前者；编辑卡同理有「整个系列 / 只改这一次」下拉。数据来自 `cli past`（刷新列表时拉一次，不进 0.6s 轮询）与 `listEvents` 新增的 `recurring` 标记。

### 验证（原始输出）

```
旧代码：MCP 契约 0/3；单次操作 1/6；节假日 0/9；常用地点 0/8；UI 接线 1/13
改后  ：MCP 3/3；单次操作 9/9；节假日 9/9；常用地点 8/8；UI 接线 13/13
        视觉契约 10/10；像素回归 0.012 / 0.406 / 0.765 全部 PASS
        三时区 npm test 全绿（202+39+13+31+20+67+386，本地模型未启动，36 条属性用例跳过）
        swiftc -typecheck（macOS 14 target）exit=0；build.sh；codesign -v --deep --strict
        x86_64 arm64；包内 skeuo.html 与源码 sha256 一致 a8343629…
```

自检快照亲眼核过：展开的木匣里三条日程各是一块带木纹的小实木板、编辑卡能填回标题/起止/地点与「范围」下拉。
**踩过并修掉**：给小木板加入场 `animation` 时，离屏渲染把动画停在起始帧 `opacity:0`，整片木板消失（项目里同款相位坑），改成静态木纹板 + 位移过渡。

### 回滚

`rollback/switch.sh` 现支持 **34…44**，新增 `src-build44`（从 `c903206` 导出，含 `cal-app` + `cal-mcp` + `scripts`）。
演练 44→43 第一次报 `a sealed resource is missing or invalid / file added: holidays.mjs, places.mjs` —— 44 新增的引擎文件残留在目标包里。
已在 switch.sh 加通用清理：切换前把「目标版本没有的引擎 .mjs」挪到 `/tmp/dsh-switch-stale-*` 备份（**不删文件、可恢复**），切回新版时 build.sh 会重新复制。重新演练 44→43→44 全过，装机包未被触碰。

### 未验证

原生玻璃合成层离屏拍不到；真机桌面下的观感、编辑/删除/展开的真人点击手感、真实 CalDAV 上「只删这一次」的 EXDATE 行为（用例走假 client）都还需人工确认。偏好已恢复 `liquidBackdrop=0` / `glassStrength=1`；**旧 App 进程要 ⌘Q 完全退出再重开**才是 build 44。

### 状态

本地提交，未 push、未打 tag（最新已发布仍 `v1.3.1`）、未发 Release、`dist/` 未动。四条红线不变。

---

## [未发布 · 本地] P0/P1：视觉回归闭环 + 中心均匀玻璃 + 回滚补齐 — 2026-11-13（build 43）

所有者拍板：「做 P0 P1，但是木板本身不要半透明」。木板 `.plank` 的 CSS 本轮**一行未动**。

### P1：为什么还会有「蒙版」和「边缘/中间不一样」

build 41 删掉了整窗白纱，但还留着三样东西：铺满全屏的 `body::after` 亮框、整窗
`.app-window` 的圆角 / inset 阴影、木板区 36px 侧向渐变 + 上下 tint 渐变。
前两样盖在 `.chrome` 之上，第三样把「中心与边缘」写成了一片渐变，而用户贴的
控制中心参考图是**中心均匀 + 一圈明确亮线**。

本轮只改 `cal-app/web/skeuo.html`：

- 删除 `html.liquid-bg body::after`、`html.liquid-bg .app-window{...}` 两块整窗 / 全屏装饰；
- `.chrome` 的 `isolation:isolate` 从 liquid 专属挪到基础规则，两种外观共用一套混合；
- 木板区 tint 收成单一 `rgba(20,17,14,var(--tint,.26))`，三档只改 `--tint`（.12/.26/.40），
  删掉 36px 侧向渐变、12px 上沿镜面、上下 tint 渐变与色散填充；
- 亮边只画在 `.plank-area::after`：1.5px 近白边（.78/.62）+ 加粗的弯月面高光 + 暗环；
  底部 fixed 层只留下沿亮线，不再铺渐变雾；
- 原生 `NSGlassEffectView` 保持满铺 `.regular` 与三档 tint（build 42 的修复不回退）。

### P0：三条地基

1. **回归用例**（`cal-app/tests/`，纯 Node / Swift 零依赖）：
   - `node cal-app/tests/glass-layout.mjs`：10 条 CSS 契约，锁死「不许再有整窗装饰、
     tint 必须均匀、亮边只在木板区、木板不透明」；
   - `zsh cal-app/tests/glass-pixel.sh`：用装机 App 的 `--snapshot` 拍开 / 关两张图，
     量上半部金属像素差；会自动 `defaults export/import` 备份并恢复 `liquidBackdrop`。
   - 刻意**没有**挂进 `npm test`：发行包内自检跑的是裁剪过的 `cal-mcp/`，没有 `cal-app/`，
     挂上去会让包内 `npm test` 找不到用例文件。
2. **回滚补齐**：`rollback/switch.sh` 现支持 `34…43`，新增 `src-build41/42/43`
   （从 `d8ce7db` / `3ddf775` / `15d1734` 的 git 对象导出，含 `cal-app`、`cal-mcp`、
   `scripts` 三份 —— 只导 `cal-app` 会缺后端与 `engine/VERSION`，第一轮导出踩过）。
3. **发布状态写清**：本地有一批未推送提交（笔数以
   `git rev-list --count origin/main..HEAD` 实测为准，写这行时是 17 笔），
   最新已发布 tag 仍是 `v1.3.1`，装机却是 `1.3.2 / build 43`。
   push / 打 tag / 发 Release 仍由所有者执行，本轮未动。

### 验证（原始输出）

旧代码（build 42）先失败：

```
液态玻璃视觉契约 10 条 … 2/10 通过，8 条失败
✗ 顶部亮边带  DIFF=22.907 MAX=91 … 阈值≤2.0
✗ 左侧亮边带  DIFF=21.160 MAX=91 … 阈值≤2.0
✓ 上半部整块  DIFF=1.055  ← 白纱那轮确实已修好，剩下的是整窗亮框
```

改后（build 43）：

```
液态玻璃视觉契约 10 条 … 10/10 通过
✓ 上半部整块  DIFF=1.329 MAX=55 … 阈值≤1.5
✓ 顶部亮边带  DIFF=0.408 MAX=55 … 阈值≤2.0
✓ 左侧亮边带  DIFF=0.837 MAX=55 … 阈值≤2.0
结果：PASS  偏好已恢复：0
```

用例自身修过两个 bug（都写在注释里）：静态契约的 `block()` 曾把 `{` 算进偏移、
跳到下一个规则造成假通过；像素工具的 y 轴曾被 `translate/scale` 翻反，
把下半部灰→黑的差（63/255）误算成上半部。修正后才开始取证。

其余：三时区 `npm test` 全绿（202+39+13+31+20+67+36+386）；`build.sh` 成功、
`codesign -v --deep --strict` 通过、`x86_64 arm64`、包内 `skeuo.html` 与源码
sha256 一致 `e466429d…`；装机 `1.3.2 / build 43`、`VERSION=1.3.2-43`；
回滚演练 41→42→43 全部通过（VERSION 分别为 1.3.2-41/42/43、后端 7 个 mjs、签名有效），
装机包未被演练触碰。编译日志里的 `CGWindowListCreateImage` deprecated 警告属
`--snapshot` 合成通道既有代码，不是本轮引入。

**未验证**：原生玻璃是合成层，离屏 `takeSnapshot` 拍不到它，所以「真机桌面透出后的
模糊强度、边缘折射、亮边与系统 22px 圆角是否对齐、三档观感」仍需用户眼睛确认；
GUI 交互（点击 / 滚动 / 拖动）本轮未做人工冒烟。偏好已恢复为 `liquidBackdrop=0`、
`glassStrength=1`；旧 App 进程需 ⌘Q 完全退出再重开才是 build 43。

### 所有者要 push 时的清单（本轮没执行）

工作区干净 + `cd cal-mcp && npm test` 全绿后：

```
git push origin main                       # 有条件放行守卫，别用 --no-verify
git tag -a v1.3.2 -m "1.3.2 / build 43" && git push origin v1.3.2
./scripts/make-release.sh 1.3.2            # 发行包要另走脚本，dist/ 本轮未动
GH_CONFIG_DIR=/tmp/ghcfg gh release create v1.3.2 dist/<dmg> dist/<zip> --notes-file dist/notes-1.3.2.md
```

红线不变：不 `--force`、不移动已发布 tag、不改测试迁就代码、不改 `dist/`、
没亲手验证的事不报成已验证。

---

## [未发布 · 本地] 玻璃只留在木板区：修白纱与边缘无模糊圈 — 2026-11-11（build 41）

用户两条反馈：① 「为啥边缘和中间透明度不一样，我想搞成那样」（指控制中心那排深色玻璃胶囊：
边沿亮、中间清）；② 「开了玻璃模式，上面拟物界面也像蒙了一层，材质都变了」。
两条都是上一版（build 40）自己造成的，已修。

### 白纱从哪来

不是系统玻璃，是网页自己画的两层**铺满整窗**的填充：

- `html.liquid-bg body::after`：`radial-gradient(120% 90px at 50% 0%, rgba(255,255,255,.30)…)`
  + `linear-gradient(108deg, 蓝 .14 …, 橙 .14)`，`position:fixed; inset:0; z-index:40`；
- `html.liquid-bg .app-window::before`：`radial-gradient(100% 64px at 50% 0%, rgba(255,255,255,.20))`
  + 对角色散，`z-index:60`。

两层都盖在 `.chrome` 之上，所以金属、绿屏、SYS 条一起被提亮。

**实测**（离线渲染同一页面、同一条演示日程，取金属面板中心像素）：

```
build 40（有白纱）  700,40 → 202 202 203
build 41（删填充）  700,40 → 175 175 176
无玻璃（对照）      700,40 → 175 175 176
```

绿屏 `700,215 → 8 35 18`、状态条 `700,330 → 150 148 150`、铜杆 `400,470 → 237 227 196`
三点三版完全一致 —— 说明被改的只有金属那层白纱。

### 边缘与中间为什么不一样（以及怎么改成用户要的那样）

上一版把 `NSGlassEffectView` 内缩 12px（`NSInsetRect(bounds, 12, 12)`）。玻璃外面因此留了
一圈 **12px、完全没过模糊的原始桌面**：同一次合成里边缘锐利、中间模糊 —— 这就是
「边缘和中间透明度不一样」的直接来源。

- 玻璃改**满铺**（`frame: bounds`，`cornerRadius = 22` 对齐窗口圆角），没有裸桌面环；
- 边界改由网页画在木板区（`html.liquid-bg .plank-area::after`，`z-index:6`、`pointer-events:none`）：
  - 1px 近白亮线（左右上三边，`.62` / `.48`）；
  - 圈内第一笔：3px 弯月面高光（`inset 3px 0 4px -3px rgba(255,255,255,.90)`）；
  - 第二笔：紧贴的暗环（`inset 7px 0 12px -10px rgba(0,0,0,.55)`）—— 玻璃的「厚度」；
  - 极淡色散：左上偏冷、右下偏暖，只在两侧 6% 内出现。
- 亮边落在 `.plank-area` 而不是整窗：天然避开金属半部；左右竖线沿 y 均匀，滚动时不会跑掉。
  底边不放在这里（会跟着内容高度滚出屏），交给 fixed 的 `.app-window::after` 补一条亮线。

**左边缘横向亮度剖面**（离线渲染，2x 像素，y=1000）：

```
x=0  247,247,247   ← 镜片亮边
x=2  223,222,222
x=4  161,159,159
x=6  145,142,140   ← 圈内高光
x=8  138,137,135
x=16 128,125,122
x=26 108,103,100   ← 衰减到木板区本色
```

10px 内从 247 掉到 108，这就是「边沿亮、中间清」的那道边。

### 顺带两处

- **磨砂 tint 由白改深**：上一版用 `rgba(246,244,239,.30)` 近白色 tint，在浅色壁纸下会把整片
  洗成米色（看着就是「蒙了一层雾」）。改成 `rgba(26,22,18,α)` / `rgba(16,13,10,α)` 的深色 tint，
  像真玻璃那样压亮度、保住后面的颜色。三档重定：清透 `.08/.18`、标准 `.20/.34`、柔和 `.34/.50`。
- `.chrome` 加 `isolation:isolate`：页面根层透明之后，`::before` 的 `mix-blend-mode:overlay`
  有机会去和窗口后面的桌面混色；隔离之后金属永远只和自己的渐变混。

### 验证

- 离线渲染（`/tmp/skeuoshot` 无桥加载 `skeuo.html`，模糊暖色底图模拟桌面经系统玻璃后的样子）：
  清透 / 标准 / 柔和三档都能看见后面的颜色，未退化成一片米白；木纹刻字清楚。
- 关闭状态四个采样点与改动前**逐点相同**，不透明度原样（`class=wood16`，玻璃层 hidden）。
- 双架构 `swiftc -typecheck` exit=0、`build.sh`、`codesign -v --deep --strict`、
  包内 `skeuo.html` 与源码 sha256 一致（一个 hash）。
- 装机 **1.3.2 / build 41**，自举引擎 `.engine-version = 1.3.2-41`。

**未验证**（本机没有屏幕采集权限，`screencapture` 报 could not create image from display，
`CGWindowListCreateImage` 拍出纯白）：真实桌面上的观感、原生玻璃满铺后的边缘折射强弱、
不同壁纸与外接屏、三档的真人取舍。以上需要用户眼睛确认。

### 状态

本地提交，未 push、未打 tag、未发 Release；`dist/` 未动。四条红线不变。

---

## [未发布 · 本地] 纯系统液态玻璃 + 三档浓度 — 2026-11-11（build 40）

用户反馈 build 39「没有模糊、边界也没有液态玻璃效果、可读性太差」，并追问
「为什么底层还有个毛玻璃？我这个版本液态玻璃不是可以直接调整模糊度吗？」

### 两条查证结论

1. **系统预设没有连续模糊度参数**。SDK 头文件里 `NSGlassEffectView` 的全部属性只有
   `contentView / cornerRadius / tintColor / style / effectIsInteractive`，
   `style` 只有 `.regular` / `.clear` 两档；SwiftUI 的 `Glass` 也只有
   `regular / clear / identity` + `tint(_:)` + `interactive(_:)`，同样没有 `blurRadius`。
   macOS 27「系统设置 → 外观」确实新增了**液态玻璃透明度滑块**（26.1 只有
   「清晰 / 着色」二元开关），但那是系统级全局偏好，App 无 API 读写；
   它只对「只用系统预设、不自己叠手工模糊」的视图生效。
2. **前两版把 `NSGlassEffectView` 用错了**。头文件写明它是「把 `contentView`
   嵌进动态玻璃」的容器视图，而我让它 `contentView = nil` 当空背景垫层。
   独立图层树探针证实内部始终有 `_NSCoreHostingView<RootView>`（SwiftUI 材质层），
   玻璃层一直都在，问题在于它没东西可包、又跟另一层毛玻璃叠在一起。

### 决定性实验：四组真实合成窗口对照

| 配置 | 木板缝隙 |
|---|---|
| 两层都关（build 39 裸透） | 彩色条纹锐利刺眼，可读性差 |
| **只留系统液态玻璃** | 条纹被柔化模糊、颜色仍可辨、圆角亮边可见 ← 正确 |
| 只留底层毛玻璃 | 一片均匀浅灰白 |
| 两层都在 | 一片均匀浅灰白（＝用户说的「完全不透明」） |

底层 `NSVisualEffectView` 是多余的双重模糊，把后面内容糊没了，**已删除**。
另一次像素对照也印证：两层都在时单独关掉液态玻璃层，平均像素差只有 1.48
（19% 像素有差异），说明上层几乎没贡献；删掉底层后它才真正起作用。

### 改动

- `ensureSkeuoContainer` 只创建 `NSGlassEffectView`：透明 `contentView`、
  `.regular`、`cornerRadius = 24`、`tintColor`、macOS 27+ `effectIsInteractive`，
  内缩 12px 让玻璃边界可见。删掉 `skeuoBlurView` 及全部相关代码。
- **新增三档浓度** `glassStrength`（清透 / 标准 / 柔和，默认标准）：
  映射 `style` + `tintColor` alpha + 网页磨砂 tint 浓度（CSS 变量）。
  这是 AppKit 没有连续参数时能做到的近似；macOS 27 系统级滑块会叠加到同一层。
- 设置页第 3 行加 `NSSegmentedControl`，外观区 4→5 行，窗口 `lift 172→208`。
- 网页层补**可见的液态玻璃边界**：`body::after` 固定定位高光边 + 圆角 +
  顶部弧光 + 四角色散、`app-window` 亮边、`plank-area` 三档磨砂 tint。
  刻意不往网页塞整区 `backdrop-filter`——滚动逐帧重算正是当年卡顿主因。
- `applyAppearance()` 回主界面时重放一次状态，避免设置页切换丢失。
- 自检：`DSH_CAL_SNAP_GLASS_INFO` 把原生玻璃层配置回传网页探针，
  `DSH_CAL_GLASS_DISABLE` 关掉玻璃层做对照，`glassDiagnostics()` 报
  `class/style/cornerRadius/contentView/strength/hostingLayer`。
- `Info.plist` 39→40（短版本仍 1.3.2，`VERSION=1.3.2-40`）。

### 验证边界（重要）

系统玻璃是**运行时合成层**：三个独立探针证实 `cacheDisplay`、
`layer.render(in:)`、`CGWindowListCreateImage` 都不画它，本机 `screencapture`
也无屏幕采集权限。所以本轮改用「真实合成窗口快照 + 结构化配置回传」分层验证，
**不把截图里看不到的东西说成已验证**。

- 双架构 `swiftc -typecheck` exit=0、JS 语法、`build.sh`、
  `codesign -v --deep --strict`、`x86_64 arm64`、包内 HTML 与源码 sha256 一致。
- 三时区 `npm test` 全绿（202+39+13+31+20+67+36+386），`--audit` 可疑 0/386。
- 合成快照三档：清透条纹饱和锐利 / 柔和被磨砂压成淡彩、刻字清楚；设置页 5 行完整。
- 状态探针：关 `class=wood16 玻璃 hidden=true`；开(柔和)
  `class=liquid-bg glass-strength-2`, `tint .46/.62`, `payloadStrength=2`,
  `glass=NSGlassEffectView style=regular r=24 cv=SET strength=2 hidden=false host=true`；
  运行时点开关同样 `hidden=false host=true`；默认档 `strength=1 / regular`。
- 帧率：开 `n=476 avg=16.8ms p95=18.0ms >33=2`；关 `n=0`（rAF 被系统暂停，不报数字）。

**未验证**：真机桌面（非自检彩色图案）透出的实际观感、macOS 27 系统级透明度
滑块与本 App 的实际联动、真人滚动/拖窗口手感、不同壁纸与外接屏、
设置页真人点击分段控件。所有临时 `defaults write` 已恢复（开关默认关、浓度默认标准）。

### 状态与回滚

本地提交 **未 push、未打 tag、未发 Release**；`dist/` 未动。
`rollback/switch.sh` 补 `src-build40`（`4ed99eb`）并演练 40↔39 闭环。
负责 push 的模型仍只需普通 `git push origin main`，四条红线不变：
不 force、不动已发布 tag（`v1.1.0` … `v1.3.1`）、不新建 tag/Release、不改 `dist/`。
装机 **1.3.2 / build 40**；若 App 正开着，**必须 ⌘Q 完全退出再重新打开**。
图标第二轮 4 版设计稿按用户要求继续「先放着」，未动任何图标文件。

---

## [未发布 · 本地] 半透明背景重做：去掉系统模糊，直接透出桌面 — 2026-11-11（build 39）

用户实测 build 37/38 的开关「完全不透明，重新搞」。复盘出两个根因，都在我这侧：

1. **运行时点开关根本没生效**。所有验证都是「启动前 `defaults write` 再启动」，
   而真实用法是在设置页点开关。上一版在设置页运行时才调
   `web.setValue(false, forKey:"drawsBackground")`（KVC 私有属性），页面已加载完，
   不会重新生效 —— 用户点完开关看到的仍是不透明 WebView。
2. **系统 `NSVisualEffectView` 把桌面糊成一片均匀色**。壁纸是纯色时，透出来就是
   一片浅灰，视觉上和「不透明的一块板」没有区别。`NSGlassEffectView` 作整窗背景
   更是直接采不到桌面（上一轮已实测）。

**重做**：不再依赖系统材质采样，也不在运行时碰 WebView 私有属性。

- WebView 创建时**一次性**设 `drawsBackground=false` / `underPageBackgroundColor=.clear`；
  开关只切 `underPageBackgroundColor`（公开属性）和网页 `html.liquid-bg` 类。
- 删掉 `NSVisualEffectView` 玻璃层，桌面内容**清晰可辨**地直接透出；网页
  `.plank-area` 只留一层极淡的白色玻璃高光 + 很淡的暗色，不再做 `backdrop-filter`。
- 金属上半部 `.chrome` 保持不透明（用户选的「只木板背后透明」）。
- 设置页第 2 行改名为「半透明背景」，默认关；`Info.plist` 38→39
  （短版本仍 1.3.2，`VERSION=1.3.2-39`）。

**自检**：网页新增 `.glass-probe` 彩色底层图案（只在探针注入时出现），
普通 `takeSnapshot` 就能拍到「木板缝隙里确实有东西」；
`DSH_CAL_SNAP_LIQUID_RUNTIME=1` 在 `didFinish` 后模拟「页面加载完再点开关」。
上一轮加的 `DSH_CAL_SNAP_COMPOSITE=1`（CGWindowListCreateImage）在这台机器当前
环境下拍出纯白图（`screencapture` 也报 could not create image from display），
**屏幕采集不可用，本轮不拿它当证据**；代码保留但不作为验证依据。

验证（亲手跑过）：双架构 `swiftc -typecheck` exit=0、拟物页 script 语法 OK、
`build.sh`、`codesign -v --deep --strict`、`x86_64 arm64`、包内 `skeuo.html`
与源码 sha256 一致；三时区 `npm test` 全绿
（202 解析 + 39 安全 + 13 账号/区域 + 31 CalDAV + 20 模型兜底 +
67 闭集策略 + 36 模型属性 + 386 蓝本），`--audit` 可疑 0/386。
三张普通快照：

```
关：      class=wood16 glass-probe       bodyBg=rgb(43,41,38)   backWindowDisplay=block
开：      class=liquid-bg wood16 glass-probe bodyBg=rgba(0,0,0,0) backWindowDisplay=none
运行时开：与「开」输出完全一致，PNG 字节数同为 1971807
```

关着时缝隙是均匀深灰；打开后是**清晰可辨的蓝/绿/橙/紫/红条纹**（测试图案，
真机换成你的桌面），一眼能看出后面有东西。运行时切换与启动时切换结果字节级一致，
说明第 1 个根因已修掉。

**帧率本轮没有重新测到**：rAF 探针这次 `n=0`（系统暂停了帧回调），不把上一轮数字
冒充本轮结果。上一轮已验证系统玻璃方案为关 17.3ms / 开 16.7ms；本轮去掉了
原生模糊层，理论上不会更慢，但**这一项标为未验证**。

**三层可回滚**：① 设置页关掉开关即回原样（默认关）；
② `zsh <会话工作区>/rollback/switch.sh 38` 整包退回你当前装机的
1.3.2 / build 38（`39` 可切回，脚本已补 38/39 两档）；
③ 本地提交未 push 可 `git revert --no-edit`。四条红线不变。

**未验证**：真机上桌面内容透出的实际观感（当前环境屏幕采集不可用，只能靠彩色
测试图案证明网页根层透明）、真人长时间滚动/拖窗口手感、不同壁纸与外接屏、
设置页真人鼠标点开关手感。**必须 ⌘Q 完全退出 App 再重开**才是 build 39。

---

## [1.3.2] — 2026-11-10（构建号 38）

外部反馈（中国大陆 iCloud 账号 + Apple Silicon）暴露了五个问题，全部核实并修掉。
其中前两个会让新用户**根本用不起来**，第三个会**弄丢能用的密码**。

### 1. 中国大陆 Apple ID 连不上（最严重）

现象：App 专用密码正确，固定 401；把 `baseUrl` 手动改成 `https://caldav.icloud.com.cn/` 就通。

- 根因一：默认地址写死 `caldav.icloud.com`，而中国区数据在 `caldav.icloud.com.cn`
  （云上贵州），是两个后端分区，设置页也没有任何地方能改服务器。
- 根因二：`isTrustedHop` 的 `SHARDED_ZONES` 白名单里**两个域名都写了**，但实现是
  「首尾必须落在同一条 zone 内」，跨条目一律拒绝。所以苹果把请求踢到
  `pXX-caldav.icloud.com.cn` 时，我们判成「重定向到不受信任的地址」并拒绝发送凭据 ——
  白名单写了、实现漏了，还没有用例。
- 修法：
  - `isTrustedHop` 把 Apple 自有 zone 当成一整组判断，跨区放行；
  - `CalDav.discover()` 遇到认证类失败（401/403）自动换另一个区重试一次，
    成功后回调 `onBaseUrlChange`，由上层写回 `config.json`，下次不再试第二遍；
  - 401 / 403 的文案改为带**服务器地址**，并提示中国区入口；两个区都拒绝时直接说
    「密码不对，这里只认 16 位 App 专用密码」。
- 实测（无凭据）：两个域名都存在且分区不同（`x-apple-user-partition` 54 vs 218/232）；
  本机假服务器上「主入口 401 → 换区 207」的路径跑通，回调只触发一次。

### 2. 钥匙串账号大小写不归一，产生重复条目

同一个 Apple ID 写成 `User@x.com` 和 `user@x.com`，会在钥匙串里留两条 `dsh-cal` 记录，
App 与 CLI 可能各读到一条 —— 症状是「命令行诊断正常、GUI 还是 401」。

- `normalizeAccount()`（去空白 + 小写）统一用在读、写、删和配置上；
- 读的时候**先归一化、再按原样兜一次**，老版本按原大小写写进去的记录仍然读得到；
- 写入归一化账号成功之后，顺手删掉「同一个邮箱但大小写不同」的旧条目。

### 3. 密码先落盘、后验证（会弄丢好密码）

`loginHeadless` 原来是 `savePassword()` 再 `listCalendars()`。密码打错时，错的已经
覆盖了钥匙串里原来正确的那个，用户从「能用」直接掉到 401，且旧密码找不回来。

- 改成：格式校验 → `verifyCredentials()` 真连一次 → 成功才写钥匙串。
  失败时明确告知「这次没有写入钥匙串，原来的密码仍然有效」。
- 对 iCloud 账号，保存前校验 **16 位**（`xxxx-xxxx-xxxx-xxxx`）。40 位那种多半是
  设备密码或主密码，直接拒绝并说清去哪生成。自定义 CalDAV 服务端不受这条限制。

### 4. 默认日历被静默改选

`names.includes('学习') ? '学习' : names[0]`：用户的「学习」不在 iCloud 可写列表里时，
默认日历会被静默改成列表第一个（反馈里是「哔哩哔哩HD」），之后每句话都写进那个日历，
界面上看不出任何变化。

- `pickDefaultCalendar()` 只接受三种来源：显式指定且存在 > 配置里那个（还在）> 「学习」；
  都没有就**留空**并返回可选列表，不替用户挑；
- `CalDav.findCalendar()` 在没给名字时**拒绝写入**（原来 `return calendars[0]`），
  写错日历比报错危险；
- App 侧：登录返回 `needsCalendar` 时留在设置页把可选日历列出来；启动时发现没有
  默认日历也停在设置页，不再用 `names.first` 顶上。

### 5. 零碎

- `cal-mcp/package.json` 的 `version` 从 1.3.0 补到 1.3.2（装机包里它一直落后于
  `Info.plist`，反馈是靠肉眼比对发现的）；
- `doctor` 的连接检查里带上实际使用的服务器地址，换过区会注明；
- 新增 `credentials-cases.mjs`（13 条：账号归一化、16 位格式、区域入口互换），
  CalDAV 用例 +7（跨区跳转、换区兜底、403 文案、默认日历拒绝写入），
  归因用例 +8（默认日历选择）；`npm test` 从 378 条涨到 386 条。

未做：公证（需要付费开发者账号），仍在「已知限制」里。

---

## [未发布 · 本地] 真半透明：木板背后换成系统玻璃，透出桌面 — 2026-11-10（build 37）

用户指出上一版「模糊背景」根本看不见后面的东西、和不透明没区别，并问 macOS 27.2
有没有液态玻璃系统预设。**两条都是对的，上一版是我做错了。**

- 系统确实有预设：SDK 里有 `NSGlassEffectView`（26.0+，`Style.regular/.clear`、
  `tintColor`、`cornerRadius`，27.0+ 还有交互响应），项目玻璃模式用的
  `NSVisualEffectView(.underWindowBackground, .behindWindow)` 是更早的系统预设。
  窗口本身也早就 `isOpaque=false` / `backgroundColor=.clear`。
- 上一版为什么不是半透明：拟物模式有三层把桌面挡死 —— `underPageBackgroundColor`
  是不透明深灰，网页 `html/body/.desktop/.plank-area` 也全是不透明深色；
  所谓「模糊」只是在糊网页自己画的那张假后窗。这次把三层一起让开。

**做法（用户选「只木板背后透明」）**：设置页第 2 行换成「液态玻璃背景」，默认关。

- 原生：`skeuoContainer` 里在 WebView 后面垫一层 `NSVisualEffectView`；
  开关开时关掉 WKWebView 的 `drawsBackground`（KVC）、`underPageBackgroundColor=.clear`，
  玻璃层显示。金属上半部 `.chrome` 保持不透明。
- 网页：`html.liquid-bg` 下 html/body/.desktop 全透明、假后窗 `display:none`、
  `.plank-area` 只留极淡暖色 tint 并去掉 `backdrop-filter`、底部雾层减弱。
- 状态仍走 `pushSkeuoState` payload 的 `liquidBackdrop` 字段，页面重载可重放。
  旧的 `blurBackdrop` 开关/键全部移除，废弃偏好也已在本机清理。
- `Info.plist` 36→37（短版本仍 1.3.1），`VERSION=1.3.1-37`。

**为什么最终没用 NSGlassEffectView**：实测它是「把 contentView 包进玻璃」的容器，
contentView 为空时当整窗背景采不到桌面，合成快照里木板缝隙仍是一片黑；
换成项目玻璃模式已验证的 `NSVisualEffectView(.behindWindow)` 后立刻透出明亮的
桌面柔光。它更适合小片玻璃控件，不适合整窗垫层。

**快照通道补了一条**：原 `renderSkeuoSnapshot` 用 `web.takeSnapshot()`，
只导 WKWebView、透明处显示为空，验证不了半透明。新增
`DSH_CAL_SNAP_COMPOSITE=1` 走 `CGWindowListCreateImage` 拍真实合成窗口（仅在
--snapshot 自检；编译有一条 macOS 14 deprecated warning，不影响产品）。
`DSH_CAL_SNAP_GLASS_BG=1` 在玻璃层下垫彩色测试底图并把 blending 改
`.withinWindow`，用来证明透明链路；产品运行永远采真实桌面。

验证（亲手跑过）：双架构 `swiftc -typecheck` exit=0、拟物页 script 语法 OK、
`build.sh`、`codesign -v --deep --strict`、`x86_64 arm64`、包内 HTML 与源码
sha256 一致、三时区 `npm test` 全绿（202+39+24+20+59+36+386）、audit 0/386。
合成快照探针：

```
关： class=wood16          bodyBg=rgb(43,41,38)  desktopBgImg=linear-gradient(…)
     plankAreaBg=rgba(58,55,51,.55)…  backWindowDisplay=block
开： class=liquid-bg wood16 bodyBg=rgba(0,0,0,0) desktopBgImg=none
     plankAreaBg=rgba(38,34,30,.1)…    backWindowDisplay=none
```

关着时缝隙是均匀深灰；打开后是明亮的浅灰白半透明，能看到桌面被系统玻璃柔化。
自检彩色底图那一版能直接看到彩色条纹被虚化，证明透明链路确实通了。
帧率（各自独立进程、激活窗口后 rAF 采样 10s）：

```
关  n=464 avg=17.3ms p95=19.0ms max=224.0ms >33=2
开  n=481 avg=16.7ms p95=18.0ms max=20.0ms  >33=0
```

系统原生玻璃比上一版网页 `backdrop-filter` 更省，没有性能退化。
所有临时 `defaults write` 验证跑完都已 `defaults delete`，默认仍是关。

**三层可回滚**：① 设置页关掉开关即回到原样（默认就是关）；
② `zsh <会话工作区>/rollback/switch.sh 36` 整包退回上一版（`37` 可切回）；
③ 本地提交未 push 可 `git revert --no-edit`。四条红线不变。

**未验证**：真人长时间滚动 / 拖窗口手感、不同壁纸与外接屏上的观感、
设置页真人鼠标点开关手感、玻璃外观模式下此开关的行为（设计上不生效）。

---

## [未发布 · 本地] 设置页新增「模糊背景」开关 — 2026-11-10（build 36）

**先看效果，默认关闭，随时可退。** 拟物木板背后的背景可以在设置页切成半透明高斯模糊。

- 基线里 `.plank-area` 原本有 `backdrop-filter:blur(20px)`，后来被一段带 `!important`
  的规则明确关掉，注释写着「滚动时不实时做整区高斯模糊 —— 那是卡顿的主因」，
  改成「预模糊后窗 + 静态暖灰」。这次不推翻那条取舍，只在 `html.blur-bg` 下
  恢复实时模糊（18px + saturate .88）、把底色从 `.55/.78` 压到 `.24/.38` 更透，
  并把后窗预模糊从 6px 降到 1.5px、透明度 .6→.82，让透上来的内容真被虚化。
- 设置页「外观」区从 3 行变 4 行：全拟物外观 / **模糊背景** / 输入框染色 / 输入框光圈；
  `buildSetup` 的 `lift` 136→172，窗口高 466→502，实测四行开关完整、无截断。
- 开关只写 `UserDefaults(blurBackdrop)`，状态放进 `pushSkeuoState` 的 payload，
  网页 `dshRender` 里 `toggle('blur-bg')`。放进 payload 而不是一次性 JS 注入，
  是为了页面重载 / 回到主界面后能重放；设置页里切换也会立刻 `evaluateJavaScript` 一次。
- 仅拟物外观生效；玻璃模式没有木板列表，开关留着但不产生视觉变化。
- `Info.plist` `CFBundleVersion` 35→36（短版本仍 `1.3.1`），`VERSION=1.3.1-36`。

**验证（亲手跑过）**：双架构 `swiftc -typecheck` exit=0、拟物页 script 语法 OK、
`build.sh` 成功、`codesign -v --deep --strict` 通过、`x86_64 arm64`、
包内 `skeuo.html` 与源码 sha256 一致。快照探针原始输出：

```
关： class=wood16                backdrop=none
     areaBg=rgba(58,55,51,.55)   backWindowFilter=blur(6px)  opacity=.6
开： class=wood16 blur-bg        backdrop=blur(18px) saturate(.88)
     areaBg=rgba(58,55,51,.24)   backWindowFilter=blur(1.5px) opacity=.82
```

关着时木板缝隙是均匀深灰；打开后透出被柔化的浅色后窗（连蓝色条带都被虚化）。
真实链路另验一次：临时 `defaults write app.dsh.calendar blurBackdrop -bool true`
后不注入任何 JS 跑快照，仍得到 `class=blur-bg wood16` / `backdrop=blur(18px)`；
**跑完已 `defaults delete` 恢复，默认仍是关**。

帧率对照（同一进程先关 4.2s 再开 4.8s，激活窗口后 rAF 采样）：

```
OFF  n=248 avg=17.0ms p95=19.0ms max=87.0ms  >33=1
ON   n=271 avg=17.7ms p95=19.8ms max=309.0ms >33=1
```

稳态基本持平（约 57–59fps），但**切换到开的那一瞬间有一次 309ms 长帧**，
是 backdrop-filter 首次建立合成层的开销，不是持续掉帧。三时区 `npm test`
全绿（202+39+24+20+59+36+386），`--audit` 可疑 0/386。

**三层可回滚**：① 设置页把「模糊背景」关掉即回到原样（本来默认就是关）；
② `zsh <会话工作区>/rollback/switch.sh 35` 整包退回 build 35（无此开关），
`switch.sh 36` 可再切回来；③ 本轮本地提交尚未 push，可 `git revert --no-edit`
或在未推送范围内 reset。四条红线不变：不 force、不动已发布 tag、不新建 tag/Release、不改 `dist/`。

**未验证**：真人连续滚动 / 拖动窗口时的长时间手感（探针是静止页面采 rAF）、
不同窗口尺寸与外接屏上的模糊观感、真机 Dock 观感；设置页真人点击开关的手感
（验证的是偏好链路与布局截图，不是真人鼠标）。

---

## [未发布 · 本地] 修拟物木板晃动延迟 — 2026-11-10（build 35）

用户报「拖动窗口时木板先不动、停了才开始晃」，进一步定位为
「滑到木板列表中间时，可见那一屏的晃动明显慢半拍」。

### 根因（与上一轮标签归属功能无关）

`skeuo.html` 的 `dshSwing` 按**列表绝对索引**排传导延迟：
`delay = i × (PH+GAP)/WAVE = i × 82/1.3 ≈ i × 63ms`。装机实测 25 块木板，
最后一块要等 **1514ms**；源码注释仍写着「最后一块比第一块晚约 0.4s」
（按 6 块左右写的，日程变多后已过时）。滚到中间时可见的第一块其实是第 3 块
（探针实测），它仍要等约 190ms，而真正的绳固定端早滚到屏幕外了。
短拖动结束后，队列里那些带 `at` 时间戳的迟到冲量才陆续兑现 ——
这就是「拖时不动、停了才晃」和「滑到中间有延迟」两个现象的共同来源。

`git diff 9952d4f` 证明上一轮只改了标签归属 / 白名单 / 自检，
没碰 `SkeuoDragView`、`dshSwing`、`frame()`/`paint()`；装机包 `skeuo.html`
与源码 sha256 一致。**不是改功能改坏的**，是既有 `WAVE` 参数被
「日程从 6 条涨到 25 条」放大了。

### 修法（用户选「起点对齐可见区」）

- 新增 `firstVisibleIndex()`：用 `getBoundingClientRect` 找当前可见的第一块，
  延迟改成 `max(0, i - base) × 63ms`。视野里第一块立刻响应，往下仍依次传导。
- 缓存键加入 `scrollTop`（100ms 缓存，滚动一变立即失效），避免刚滚完就拖窗口时
  头 100ms 还拿上一屏的起点。
- 给视野下方远处节点封顶 **480ms**，避免迟到冲量在短拖动结束后继续兑现；
  可见区手感不受影响。
- 每级 63ms 和 `WAVE=1.3` 一个字没动，保留「从上甩下去」的层次感。

### 验证（`DSH_CAL_SNAP_JS` 探针，滚动到 600 / 1200 两处取样）

```
VIS scroll=600  base=3  nodes=25 firstVisible=0ms next=63ms max=480ms
VIS scroll=1200 base=11 cacheInvalidated=true
paint n=126 avg=20.6 p95=18.0 >33=3
```
对照组（旧公式）同一批节点延迟为 `0,63,126,…,1514ms`。另跑了三组帧率探针：
纯渲染 57–60fps、`paint` 平均 0.08ms/帧、叠加本地模型归属后 0 帧 >33ms ——
排除了 IPC、模型占用和渲染瓶颈，才把嫌疑收敛到传导延迟本身。
JS 语法检查通过、`codesign -v --deep --strict`、`x86_64 arm64`、
包内 `skeuo.html` 与源码 sha256 一致、三时区 `npm test` 全绿
（202+39+24+20+59+36+386）。

装机 `1.3.1 / build 35`（`VERSION=1.3.1-35`）。**若 App 正在运行，需 ⌘Q 后重新打开**
才能加载新的 `skeuo.html`。未验证：真人长拖动手感、不同滚动位置的观感。

本地提交，未 push / 未打 tag / 未发 Release；`dist/` 未动。
图标第二轮设计稿仍放在会话工作区 `icon-preview/round2/`，按用户要求「先放着」，
未改任何图标代码。

---

## [未发布 · 本地] 自动标签归属 + 闭集约束 + 自举修复 — 2026-11-10（build 34）

### 新功能：自动识别对话框里日程的标签归属

对话里不打 `#标签` 时，输入停顿 **2 秒**后问一次**本地模型**，在「学习 / 生活」里二选一；
判不准（或超时、模型未就绪、乱答）一律回落默认日历。界面把模型判出的标签标成
「生活 · 模型」，和用户自己写的可区分。玻璃版与拟物版共用同一套调度。

**选型：模型管语义，规则管边界**（用户拍板用本地模型，本机 `ollama / qwen3:8b` 常驻，
不需要网络）。实测数据：

```
受限提示热态 280–470ms，冷启动 2867ms；同一句重复 5 次输出一致（temperature 0）
  明天晚上写作业 → 学习   明天晚上吃火锅 → 生活
  下周三交高数论文 → 学习   明天取快递 → 生活
自由提示（不给候选）→「饮食」「运动」「健康」「医疗」「作业」「休闲」全在库外
越界诱导「#临时」/「标签是不存在的标签」→ 模型仍判「学习」，会覆盖显式标签
```

所以提示词闭集**不能算保证**：模型返回值一律再过 `projectModelTag` 代码白名单。

### 两条硬约束

1. **标签库有限且闭合**：合法输出全集是运行时从 `cals` 拉到并缓存的库（本机实测 14 个：
   学习、生活、家庭、特别事件 + 10 个 `课表-*`）；自动归属候选集**只有 `{学习, 生活}` + 未指定**，
   其余日历仍靠显式 `#课表-数学` 或手动下拉精确命中，模型完全不介入。
2. **所有日程的标签一定在库内，不该出现库外标签**：这是独立于选型的正确性缺陷，四处一起修——
   - `src/calendar-policy.mjs`（新增纯函数层）：`exactCalendarMatch` 精确全等、`projectModelTag`
     白名单投影、`resolveCalendar` 优先级「显式 > 模型 > 默认」，输出恒 `∈ 库 ∪ {undefined}`。
     显式标签库外时**不让模型顶替**，只记 `rejected` 并回落默认。
   - `cli.mjs`：新增 `tag` 子命令；`parse` 的 `calendar` 输出过投影（库外名字不再被界面当成已选中），
     新加 `--tag` 供 2 秒停顿那次解析顺带问模型。
   - `tools.mjs addEvent`：写入前过决策层，返回 `tagSource` / `tagRejected`。
   - `caldav.mjs`：写入路径 `findCalendar(..., exactOnly:true)` 禁子串模糊；查询/删除/修改保留旧容错。
     旧行为下 `findCalendar('课表')` 会**静默投进「课表-数学」**，比报错更危险。
   - `App.swift selectCalendar` 拒绝库外名（旧实现把 `#临时` 直接显示为已选中，按回车才报错）。

刻意**不改 `nlp.mjs` / `parseEvent`**：那是忠实解析用户原文的纯解析层，输出被
`parse-corpus.snapshot.txt` 逐行冻住（只许追加）。独立成层后旧 378 行零变化，
决策层可以用 mock 模型输出写死断言，结果不随模型版本漂移。

### 顺带修掉一个更严重的部署 bug

`build.sh` 原来把 `engine/VERSION` 只写成短版本 `1.3.1`，而 `App.swift Bootstrap.ensure()`
只比这个字符串决定要不要重装 `~/.local/share/dsh-cal/`。**同一个 1.3.x 里升 build 号，
装机包换了、用户实际跑的后端副本却一直没换** —— 本次探针第一次跑出来
`TAG result calendar=<null>`，追下去才发现 `--tag` 在旧副本里根本不存在；
前几轮的后端解析修复很可能同样没真正进过运行中的 App。
现在 `VERSION` 写成 `1.3.1-34`（短版本-构建号），每次升 build 都会触发自举重装。
实测重打包后 stamp 从 `1.3.1` 变成 `1.3.1-34`，6 个后端文件与源码 sha256 逐字节一致。

### 回归体系（每次更新都跑）

- `calendar-policy-cases.mjs` **59 条确定性硬断言**（投影 / 优先级 / 回落 / 禁子串 / mock 模型脏值），
  加入 `npm test`；新增用例在旧代码上先以 `ERR_MODULE_NOT_FOUND` + 复现脚本证明失败。
- `calendar-model-cases.mjs` **36 条模型属性测试**（12 句 × 3 性质）：只断言
  「输出必 ∈ 闭集」，不断言具体标签；模型不可用会明确打印跳过，**不写进蓝本快照**，
  免得换模型版本就把「只许追加」闸门刷爆。
- 蓝本 378→**386**（Q 组 8 条归属输入，含用户报过的库外标签句子），旧 378 行 `diff` 零差异，
  `--audit` 可疑 0/386。

### 验证（亲手跑过的原始输出）

```
202/202 通过  ✓ 39 安全  ✓ 24 CalDAV  ✓ 20 模型兜底
59/59 闭集断言  ✓ 36/36 模型属性（ollama/qwen3:8b）  ✓ 386 条蓝本完全一致
```
本机 / `TZ=UTC` / `TZ=America/New_York` 三套全绿。双架构 `swiftc -typecheck` exit=0；
`build.sh` 成功、`codesign -v --deep --strict` 通过、`x86_64 arm64`、装机 `1.3.1 / build 34`。
端到端 mock（拦住写入、不碰真实日历）：`#临时` → 写「学习」`source=fallback rejected=["临时"]`、
`#学习` → `source=explicit`、`明天晚上吃火锅` → 写「生活」`source=model`、
`calendar:"课表"` → 回落并 `rejected=["课表"]`，全部 `在库内=true`。
包内 / 自举副本 CLI 冒烟：`tag` 三句全对、`parse --tag` 无标签→生活、
`#临时`→`calendar=null hasExplicitTag=true`、`#学习`→`source=explicit`。
两个外观模式的真实快照探针：拟物 `TAG-PROBE modelChip=true` 且界面显示「生活 · 模型」；
玻璃 `TAG result calendar=生活 source=model`。App 当前未运行，下次打开就是 build 34。

### 未验证（不拿编译/探针冒充）

真人连续打字时 2 秒防抖手感、玻璃模式真人 IME 与翻候选、真实 CalDAV 写入往返与失败回滚、
模型冷启动（2.9s）落在 2 秒停顿里的体验、换模型/换量化后的标签准确率。

本地提交，**未 push、未打 tag、未发 Release**；`dist/` 未动。
负责 push 的模型只需普通 `git push origin main`；领先笔数以 `git rev-list --count origin/main..main`
实测为准，别照抄文档里的数字。四条红线不变：不 force、不动已发布 tag（`v1.1.0` … `v1.3.1`）、
不新建 tag/Release、不改 `dist/`。非快进先 `git fetch` 并询问。

---

## [未发布 · 本地] 交互三修 + 装机 build 33 — 2026-11-10

用户实测报了三个问题，逐个追到根因；本轮**改了 App 并重新打包安装到本机**
（1.3.1 / build 33，App 当时未运行，下次打开就是修复版）。`dist/` 仍未动。

### ① 拼音输入法打「d」按回车选字，直接挂上了日程

两个入口都漏了组字态判断：

- 玻璃模式 `App.swift` 的 `textView(_:doCommandBy:)` 收到 `insertNewline` 就无条件
  `addEvent()`；现在先看 `hasMarkedText()`，组字态把回车吞掉（返回 true 但什么都不做），
  交给输入法上屏，选完字再按一次回车才提交。`addEvent()` 开头也加了同样的兜底，
  挡住「候选窗还开着就点添加按钮」和拟物页的 submit 消息。
- 拟物页 `skeuo.html` 的 `keydown` 原来只写 `if (e.key === 'Enter') submit()`。
  现在用 `compositionstart/end` 自维护标志 + `e.isComposing` + `keyCode 229` 三道拦截，
  并用 `justEnded`（0ms 定时器）跨过「compositionend 紧跟同一次 keydown」这个经典坑；
  `submit()` 本身也检查组字态，连点按钮也挡。

### ② 删除点确认后不立刻消失、要确认两次、非常卡顿

根因是 `deleteItem()` 只在 `rm` 网络成功后才 `refreshAgenda()`，而 `rm` + 那次 `ls`
（14 个日历逐个拉）实测要 5~8 秒；这段时间木板一动不动，用户以为没删成又确认一次。

- `skeuo.html` 的 `doDelete()` 改成**乐观摘板**：先从 `items` 移除并立刻 `render(-1)`，
  再发 `post({type:'delete'})`。
- `App.swift` 的 `deleteItem()` 同步乐观：先从 `agenda` 移除、立刻重绘并 `pushSkeuoState()`，
  网络请求在后台跑；失败整份回滚（保存删除前的数组快照），界面不骗人。
  另加 `deletingUids` 防止一次删除在飞时重复点击。CLI 的 `rm` 用精确 uid 时
  `ok` 正常返回，不存在「后端还要第二次 confirm」，已排除。

### ③ `#学习@大学` 报「不存在名为…的标签」写入失败

**源码级真 bug**（不只是装机旧后端）：`parseCalendarTag` 的 `#标签` 正则没排除 `@`，
把「学习@大学」整串当成日历名；日历列表里恰好有「学习」时会被上一轮的前缀切分碰巧救下，
换个名字就必现。`@大学#生活` 还会把后一个标签吞进地点，变成「大学#生活」。

- `parseCalendarTag` 的 `#标签`、`标签：X` 两处字符类排除 `@` / `＠`；
  `parseEvent` 的多标签循环同步；`parseLocation` 的 `@地点` 分支改用 `landmarkEnd()`
  切右边界（原来直接返回贪婪匹配到的整串）。
- 修后 `明天晚上写作业#学习@大学` → 标题「写作业」、地点「大学」、日历「学习」，
  且 `calendarNames` 为空或不含「学习」时结果一样。

### 回归与验证

- `parse-cases.mjs` 194 → **202**（+8 条硬断言，特意用不在日历表里的「临时」标签钉住）；
  示例库蓝本 369 → **378**（+9 条，P 组「回归·标签地点」），`--record` 的
  「只许追加」闸门照旧生效。旧 369 行输出 `diff` **零差异**。
- `npm test` 本机 / UTC / 纽约三套全绿：`202/202` + 39 + 24 + 20 + `378` 条蓝本；
  `--audit` 可疑 **0/378**。
- 双架构 `swiftc -typecheck` exit=0 无警告；拟物页 `<script>` 语法检查通过；
  `build.sh` 成功，`codesign -v --deep --strict` 通过、`x86_64 arm64`、build 33；
  包内 `engine/src/nlp.mjs` 与 `web/skeuo.html` 与源码 **sha256 逐字节一致**；
  用**包内**后端跑用户那句，输出 `写作业 / 大学 / 学习 / 19:00–20:00`。
- 网页侧两个行为用项目自带的 `DSH_CAL_SNAP_JS` 通道**亲手探针**（全程拦截
  `postMessage`，没有真写/真删任何日程）：
  - 组字态探针：`intercepted=true composingEnter=0 justEndedEnter=0 normalEnter=2`
    —— 组字态和刚结束组字的回车都不提交，正常回车才提交。
  - 删除探针：`before=24 after=23 opened=true closed=true removed=true calls=delete:…`
    —— 确认一次就立刻摘板并发出 delete。

### 未验证（如实列出，不能拿编译/探针冒充）

- 玻璃模式的 IME 回车是标准 `hasMarkedText()` 判断，只做了代码审查 + 编译，
  **真人打拼音 / 翻候选 / Esc 取消的手感未验证**（探针覆盖的是拟物网页侧）。
- 真实 CalDAV DELETE 往返、失败回滚在真机上的表现、删除后的滚动/动画手感，
  以及「点叉叉 → 点摘下」的真人鼠标手感，都未验证。
- 装机版已更新文件，但**没有重启 App**（当时未运行），请打开后亲自试这三个场景。

### 状态

本地提交，**未 push、未打 tag、未发 Release**；`dist/` 未动。
上一轮那 3 笔已经推到 `origin/main`（`f091b0c`）；本轮的本地提交
（解析修复 / 界面修复 / 更新日志 / 状态校正）都还没推。领先笔数一律以
`git rev-list --count origin/main..main` 实测为准，别拿本文数字对表。
负责 push 的模型仍只需普通 `git push origin main`，四条红线不变：
不 force、不动已发布 tag（`v1.1.0` … `v1.3.1`）、不新建 tag/Release、不改 `dist/`。

---

## [未发布 · 本地] 口语解析深度回归 — 2026-11-10

只改 `cal-mcp/` 后端解析与测试，**没有改 App、没有打包、没有升版本号**：
当前装机仍是 1.3.1（build 32），内嵌的 `src/nlp.mjs` 要等下次走
`scripts/make-release.sh` 打包才会带上这批修复。`dist/` 按约定没动。

### 用户实测报上来的三句

| 输入 | 修复前 | 修复后 |
|---|---|---|
| `明天晚八点四十到九点半做暑假作业五在图书馆。` | `08:40–09:30`（差 12 小时），标题「晚做暑假作业五」 | `20:40–21:30`，标题「做暑假作业五」，地点「图书馆」 |
| `中午在宿舍里睡觉#学习` | 标题「里睡觉」 | 标题「睡觉」，地点「宿舍」，日历「学习」 |
| `明天下午在图书馆里学习半个小时` | 标题「里学习」 | 标题「学习」，地点「图书馆」，`14:00–14:30` |

### 深挖出来的五类根因（不止这三句）

1. **单字时段词**：`PERIOD` 只收「晚上 / 早上 / 中午」等双字词，「晚八点」「早八点」
   「午十二点」「夜十点」的时段完全没生效 —— 差 12 小时，单字还烂在标题里。
   新增 `CLOCK_PERIOD`：单字**只在后面紧跟钟点时**才算时间词，再归一化成
   「晚上 / 早上 / 中午 / 夜里」复用既有 `applyPeriod` / `NIGHT_PERIOD`
   （「晚十二点」因此正确落到次日 00:00）。「晚饭 / 早点 / 夜宵」一个字都不会被削。
2. **地点后的方位词**：「在宿舍里睡觉」切出地点后「里」粘在标题上。新增 `PLACE_TAIL` +
   `refineLocation()`，把「里 / 里面 / 中 / 内 / 外面 / 旁边 / 上 / 下」并进地点片段一起删；
   「上课 / 内部 / 中文 / 下午」用负向断言挡住，不会削掉半个词。显式
   `地点：图书馆里自习` 还会把被吞进 `location` 的动作还给标题。
3. **冒号钟点被当介词**：`到9:30在图书馆` 的负向断言只写了 `[点时]`，漏了冒号，
   地点错成「9:30在图书馆」。断言补上 `:：`。
4. **钟点数字被当星期连写**：「下周三七点」的「七」既是钟点又是星期字符（七＝周日），
   `parseDate` / `parseRepeat` 把它连着「三」吞进日期 → 整句掉成全天日程、
   标题「下周看剧」，带时长时直接报错；「每周三七点」变成每周三 + 周日。
   三处正则统一加边界：星期字符后紧跟「点 / 时 / :」不算连写。
5. **标签吞时长**：`#生活半个小时` 的日历名被读成「生活半个小时」。
   `parseCalendarTag` 优先按已知日历名前缀切，未知名字按时长 / 时间词兜底切。

### 示例库与「永不再犯」

- `parse-corpus.mjs` 新增 **N. 回归错例 / O. 数字误吞** 两组共 **64 条**（蓝本 305 → **369**），
  用户三句原样收在 `回归·用户原句`；另含「晚饭 / 早点 / 内部 / 上海」等反例和
  「周一三五 / 周六十点」等对照组。
- `parse-cases.mjs` 新增 **26 条写死期望值的硬断言**（用例 168 → **194**），
  即使有人重刷快照也守得住；runner 现在会把「本该解析却抛错」记为失败，
  而不是崩掉整份用例表。
- `parse-corpus.mjs --record` 加了**只许追加闸门**：旧行一旦变化或条目被删就直接拒绝，
  必须先逐条看 `--show` 再显式 `--record-force`。亲手验过：故意改坏第 1 行后
  `--record` 报 `✗ 已有 1 条蓝本输出变了（行号：1）` 并退出 1。
- 这条链路每次更新都会跑：`npm test` 包含 `parse-cases` + `parse-corpus` 快照比对；
  `.git/hooks/pre-push`、CI 的 push/PR job、`scripts/make-release.sh`（源码与包内两处）
  全都跑 `npm test`。**回归示例只许追加，不许删、不许改来迁就解析器。**

### 验证（亲手跑过，原始输出）

- `npm test` 本机 / `TZ=UTC` / `TZ=America/New_York` 三套全绿，每套最后五行都是
  `194/194 通过`、`✓ 39 条安全用例全部通过`、`✓ 24 条 CalDAV 用例全部通过`、
  `✓ 20 条模型兜底用例全部通过`、`✓ 369 条口语解析与核验蓝本完全一致`。
- 新增用例在**旧代码**上精准失败：第一批 `170/188 通过`（18 条失败）、
  第二批 `188/194 通过`（6 条失败），逐条失败输出留在工作日志。
- 旧 305 行蓝本输出 `diff` **零差异**；306–360、362–369 行也零差异，
  唯一变化是新增第 361 行（本轮要修的日历名「生活半个小时」→「生活」）。
- 1200 组「日期 × 时段 × 钟点 × 动作 × 地点 × 标签 × 时长」组合模糊测试：
  修复前 3 条意外报错，修复后 **0 报错、0 可疑**。
- `node cli.mjs parse` 冒烟三句（真实时钟）：`20:40–21:30 / 12:00–13:00 / 14:00–14:30`，
  标题、地点、日历都对。

### 已知边界（不是 bug，别「修好」）

- 单字「晚 / 早 / 午 / 夜」**只在后面紧跟钟点时**才当时段词。单独一个「晚」字
  （「明天晚开会」）仍按没有钟点处理，因为「晚饭 / 早点 / 夜宵 / 夜跑」这类普通词
  无法可靠区分 —— 沿用「报错优于猜测」的取舍，不为它猜一个 19:00。
- LANDMARKS 词表之外的地点（「在树下面看书」）不识别为地点、整句当标题，行为未变。

### 状态与给负责 push 的模型

本地提交，**未 push、未打 tag、未发 Release、未重新打包**；`dist/` 未动。
负责 push 的模型只需：

```bash
cd /Users/unix/WorkBuddy/2026-11-03-19-34-56
git status                  # 应为空
git log --oneline -1        # 本次提交的短 hash
git push origin main        # 普通快进推送
```

四条红线：① 不要 `git push --force` / `--force-with-lease`；② 不要移动或重打已发布 tag
（`v1.1.0` … `v1.3.1`）；③ 不要新建 tag 或 Release（要发版就升版本号走 `make-release.sh`）；
④ 不要改 `dist/`。非快进时先 `git fetch` 并回来问，别自行处理。

---

## [1.3.1] — 2026-11-09（构建号 32）

已发布（tag `v1.3.1`）。完整发行说明见 `dist/notes-1.3.1.md`，界面层逐轮细节见
`docs/skeuo-webview-notes.md`。本版是拟物外观从「能用」到「可交付」的收口，
含 build 12–31 共 23 笔提交。已发布 tag（`v1.1.0` … `v1.3.0`）一个没动，没有 force push。

### 一、拟物外观（build 12–24）

- **木纹**：弃掉每块 200 个 DOM 节点的程序化噪声（上一版滚动卡顿的根因），改预烘焙贴图
  `wood-sprite.png`（760×216，四块）。之后按锯法分直纹 / 山纹 / 波纹三族，
  `kind = t % 3` 按槽位查表保证相邻两块不同族；每块单独画到临时 canvas 求平均亮度、
  与目标 96 的差用 `source-atop` 极淡白/黑罩补平，解决「第一块太黑」「四五块长得一样」。
- **绳子**：退回木板背面（叠到板前是物理错误）；`.rope-seg` 与孔内 `.rope-thru` 共用
  同一条材质规则。原来把 `--rope-bg` 定义在 `:root` 里，`var()` 在声明处就被算死，
  `:nth-child(even)` 的镜像捻向静默失效 —— 改成一条规则写两个选择器。弦角按两孔真实
  竖向距离 82px 算（不是板间缝隙 28px），`transform-origin` 定到上方孔。
- **铜件**：穿孔改成球面渐变（20→24px，孔径 12.8px）；挂杆的 `filter:url(#brassBrush)`
  在空 `::before` 上出不了图（放大 7 倍零噪点），改用四层互质周期
  `repeating-linear-gradient`（1.7 / 2.3 / 3.1 / 4.7）+ `overlay` 做金属拉丝。
- **滚动**：取证确认这台 `WKWebView` 的视图树里没有 `NSScrollView`、也不派发滚轮事件
  （`window.scrollTo` 有效、`web.scrollWheel()` 后 DOM 计数恒为 0）。改为
  `NSEvent.addLocalMonitorForEvents(matching: .scrollWheel)` 在事件分发前截取、
  8ms 合批后调页面 `dshScroll(dy)`。其间试过页面 `takeover` 与覆写容器 `scrollWheel`，
  两条路都会把滚动锁死（方向还不可逆），已整段删除 —— 别再往那两个方向改。
- **摆动物理**：冲量改成逐条排队派发。原来每个节点只存一个待发冲量和一个到达时间，
  而拖动每 40ms 来一次事件、每次都把到达时间往后推，靠下的节点（延迟 126–410ms）
  整个拖动期间一次都收不到 —— 峰值是 5.47 / 1.73 / 0.94 / 0.90 / 2.30 / 4.50 的 U 形。
  改成排队兑现后为 5.63 … 6.40 的近似平铺。拖窗纵向速度也参与（`dshSwing(vx, vy)`，
  走垂直驱动单摆的参数共振，系数约为横向的六成）；倾角上限 1.4° → 1.7°（修正派发后
  各块峰值都顶到 1.39°，等于一直被削平，摆到极限那一下是「停住」而不是自然过零）。
- **输入面板**：`input` 撑满整块绿屏（`padding:36px 0`），整个面板 `mousedown` 兜底聚焦；
  `acceptsFirstMouse` 让「非前台窗口的首次点击」一次生效（系统默认只用来激活窗口）；
  打开即聚焦，并给绿屏加亮绿描边 + 内发光，让「有没有点上」看得出来。
- **写入反馈**：拟物输入框是网页 `<input>`，不属于任何 `NSTextView`，
  `textDidChange` 永远不会响 —— 上一版整条识别链断在起点，小牌恒为空。
  现在页面 debounce 250ms 把话推给原生、跑与玻璃版同一个 `parse` 后端。
  写入成功后先用返回的 uid 本地插一条，`ls` 回来再整份替换（同 uid 不重复），
  新木板从 5.5s 缩到 3.3s 出现，并只在它不在视口里时自动滚过去。

### 二、界面细化（build 25–29）

- 关键词胶囊换成**六色呼吸 LED 灯阵**（事项 / 时间 / 地点 / 重复 / 标签 / 提醒），
  识别结果同时进 `SYS` 状态屏。
- 删除键 + 二次确认；修冲突误报；修底部白底与绳尾；木板收窄、logo 居中。
- 清掉 `SYS` 栏残留的解析报错；修标题栏 `hitTest` 吞掉窗口中下部点击（确认卡片点不了）。
- 删掉自定义 `hitTest` 改用几何 `frame`，加事件分发前焦点兜底，修点击失焦闪烁。
- 绳尾改预烘焙贴图 `rope-tail.png`（`cal-app/web/bake_rope_tail.py` 生成）；
  修玻璃模式组字态提示词重叠。

### 三、外观联动与设置页（build 30）

- **切换外观同步换 Dock 图标**：新增 `AppIconSkeuo.icns`，`applyAppearance()` 调
  `applyAppIcon()` 按 `appearanceStyle` 设 `NSApp.applicationIconImage`。
  图标源图 `cal-app/web/icon-skeuo-1024.png`，`make-skeuo-icon.sh` 生成 10 尺寸 iconset。
  `build.sh` 的 stage 打包**和** `install_file` 清单两处都要加（只加前者会报
  `sealed resource missing`）。
- 外观入口从「窗口」菜单移到「日历 → 设置…（⌘,）→ 外观」，新增「全拟物外观」开关；
  设置页高度 430 → 466。
- **拟物模式下设置页此前完全不可见**：`contentView` 是整屏 `WKWebView`，设置在玻璃
  `shell` 里被整个盖住。现在 `openSettings()` 临时挂回 `shell` 并恢复红绿灯，
  离开时再按当前外观复原。
- 拨开关只存偏好 + 换图标，界面改动等回主界面生效，避免填账号密码时设置页被替换。
- 自检开关：`DSH_CAL_ICONPROBE=1`（外观 / 图标资源 / 旧菜单项）、
  `DSH_CAL_APPEARANCE_FLIP=1`（只翻内存外观，不写偏好）。

### 四、绳尾与设置页关闭（build 31）

- **绳尾贴图不跟着绳子动**：`.rope-tail` 是 `position:absolute` 的静态 div，
  `paint()` 只驱动 `.plank` 和 `.rope-seg`，从没碰过它。现在两根尾巴收进 `tails[]`，
  `transform-origin` 设成 `50% -94px`（算出来正是最后一个穿孔的位置），逐帧写与末段
  完全相同的 `translate3d + rotate`。**右侧那根必须显式补 `scaleX(-1)`**：`.rope-tail.flip`
  的镜像写在类里，一旦有 inline transform 就整条被覆盖。
- **关掉设置页连日历一起退出**：设置页是同一窗口换 `contentView`，而 `window.delegate`
  从没设过、`applicationShouldTerminateAfterLastWindowClosed` 恒为 `true` —— 红绿灯一关
  就走「关窗即退出」。现在 `AppDelegate` 实现 `windowShouldClose`：还在设置页就
  `buildMain()` 并 `return false`，主界面才放行退出。
- 连带两处：关闭流程里 `setContentSize` 会被 AppKit 吞掉，必须等下一轮 runloop；
  拟物模式下 `slot` 不在视图树里、收不到 autoresize，尺寸要手动对齐到 `contentView.bounds`。

### 五、构建 / 安装

- **装完起不来**：`build.sh` 的 `install_file` 原来用 `cat >` 原地覆写已安装的二进制，
  签名的页哈希按 inode 缓存，同一 inode 内容变了就 `Invalid Page`，进程被 SIGKILL
  （exit 137），而 `codesign -v` 一切正常。改成写同目录临时文件再 `mv`（换 inode，
  不算删除，不触发删除保护）。

### 边界 / 已知限制

- **Finder 里的静态 `.app` 图标**由 `Info.plist` 的 `CFBundleIconFile` 决定（玻璃版），
  运行时改不了；随外观切换的是 Dock、⌘Tab、应用切换器里的运行时图标。
- 设置页拨开关后不点「保存」直接关窗口：图标已变、界面待下次回主界面生效。
- 点开设置时日历界面仍会被顶掉（同一窗口换视图）。本版只做「关掉能回来」。
- 真人用鼠标点 `SoftSwitch`、用红绿灯关设置页未做人工验证；自检走同一条代码路径。

---

## [1.3.0] — 2026-11-08

已发布（tag `v1.3.0`，构建号 9）。完整发行说明见 `dist/notes-1.3.0.md`。
build 10–31 的界面迭代记在 `docs/skeuo-webview-notes.md`，随 1.3.1 一并发布。

## [1.2.2] 及更早

见 `dist/notes-1.2.2.md`、`dist/notes-1.2.1.md`、`dist/notes-1.2.0.md`、
`dist/notes-1.1.1.md`。

---

## 给负责 push 的模型

1.3.1 的发布流程（本版已按此执行，后续版本照抄）：

```bash
cd /Users/unix/WorkBuddy/2026-11-03-19-34-56
git status                                  # 应为 clean
./scripts/make-release.sh 1.3.1             # 跑测试 + 编译通用包 + zip/dmg，要求工作区干净
git tag v1.3.1 && git push origin main v1.3.1
gh release create v1.3.1 dist/dsh-cal-1.3.1-macos.dmg dist/dsh-cal-1.3.1-macos.zip \
  --title "DSH 日历 v1.3.1" --notes-file dist/notes-1.3.1.md
```

红线：

- **不要** `git push --force` / `--force-with-lease`
- **不要** 移动或删除任何已发布 tag（`v1.1.0` … `v1.3.1`）
- **不要** 改 `dist/` 下历史版本的发行包；新版本另起 `dsh-cal-<版本>-macos.*`
- 若推送提示非快进，先 `git fetch` 查清远端状态再问用户，不要自行 rebase / force

**代理坑**：本机 `127.0.0.1:52961` 的 CONNECT 隧道约有四分之一概率 502。
HTTP/2 下会连续失败在同一句 `CONNECT tunnel failed, response 502`，
换成 `git -c http.version=HTTP/1.1 push` 一次就过。别去怀疑凭据 ——
钥匙串里 `zbeabr` 的 `gho_` token 是好的。
