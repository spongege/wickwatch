# Panel interaction study · 面板交互研究

[Interactive prototype / 交互原型](motion-study.html) · [Current app / 当前版本](../../README.md)

Download the HTML file and open it in a browser to try the design offline. It simulates the interaction and never requests a macOS power assertion. The shipped v0.3.0 interface and its native performance measurements are documented separately. [v0.3.0 measurements](../performance.md)

下载 HTML 文件，用浏览器打开即可离线体验。原型模拟守候状态；真正的系统唤醒由 macOS 应用提供。当前版本的原生内存、CPU 和启动数据见[实测报告](../performance.md)。

## Design decisions · 设计依据

| 交互 | 0.3.0 的现状 | 原型要验证的改进 |
| --- | --- | --- |
| 读守候状态 | 标题、铜灯和截止时刻同屏，点灯与熄灯直接换画面 | 保持金属灯架和文字位置稳定，让火焰与光晕只在状态变化时过渡一次。标题和形状同时传达状态。 |
| 在任务之间切页 | 四页标签各自绘制选中底色，标签栏过渡 140 ms | 让选中标记跟着操作移动。正文立即接收点击和键盘输入，连续切换时直接转向最终目标。 |
| 识别可操作项 | 悬停工具栏已有 120 ms 的反馈；面板内长短标签后的开关位置不齐 | 开关统一右对齐，用稳定的控件列、清楚的焦点框和等宽数字帮助扫读。保持菜单和弹层的系统交互习惯。 |
| 回到手头工作 | 点外、切应用及 Esc 可收起面板，页签和草稿保留 | 关闭立即生效，重开时拿回原上下文。把开关守候和收起界面当作两个独立动作来验证。 |

The proposed visual language keeps the copper lantern and uses a restrained accent for selection, aligned controls and tabular time. The timing ranges are design experiments. Try 120–180 ms for the selection indicator and 160–220 ms for one light change. SwiftUI’s existing 120 ms hover and 140 ms tab settings provide a point of comparison. No native frame-time or click-to-display latency result follows from browser animation timings.

建议保留铜色提灯，用有限的强调色、对齐的控件和稳定的时间数字形成科技感。可先尝试选中标记 120–180 ms、灯光变化 160–220 ms。这些是待验证的体验参数。浏览器中的切换效果不能作为 AppKit 帧耗时或输入延迟的测量结果。

## Sources · 调研来源

- Apple recommends purposeful motion that gives feedback, stays brief, can be interrupted and respects accessibility settings. For this panel, animate the specific element whose state changed. A periodic decorative animation would introduce work throughout an otherwise idle session. Apple 强调反馈要有目的、简短、可中断，并随辅助功能设置调整。[Apple HIG — Motion](https://developer.apple.com/design/human-interface-guidelines/motion)
- Short and predictable tab labels, keyboard focus, non-color cues and Reduce Motion all matter in a compact utility. Keep the page names in place when switching and make the selection and lamp state legible with movement disabled. 页签保持简短，焦点和状态可在静态画面中识别。[Apple HIG — Tab views](https://developer.apple.com/design/human-interface-guidelines/tab-views) · [Apple HIG — Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility) · [SwiftUI — accessibilityReduceMotion](https://developer.apple.com/documentation/swiftui/environmentvalues/accessibilityreducemotion)
- The open-source macOS menu bar monitor Stats builds popup controls before display and releases the controls when hidden while retaining readings. Its popup explicitly disables window animation. Wickwatch can keep window dismissal immediate and spend its motion budget on a selected tab or a lamp transition. Stats 的面板采用按需构建、隐藏释放控件的做法，并保留读数；守候工具同样可把视觉反馈集中在用户刚刚操作的控件上。[Stats popup implementation, pinned revision](https://github.com/exelban/stats/blob/1eb1883096d28733d9deee6b94741d74417d82f0/Kit/module/popup.swift)

## Browser verification · 浏览器验证

On the Linux devbox, Chromium 141 exercised desktop and 360-pixel layouts, start/end/extend, unlimited sessions, display switching, panel dismissal and reopening during a session, Escape focus restoration, keyboard navigation, rapid tab reversal, unsaved drafts, the simulated 90-second grace deadline and system Reduce Motion. The 360-pixel layout had no horizontal overflow. The prototype needs no network access and schedules updates only for visible minute changes or expirations.

在 Linux devbox 的 Chromium 141 中已验证桌面与 360 像素宽度、开始/结束/延长守候、不限时、屏幕开关、点外收起与恢复、Esc 焦点归还、键盘导航、快速反向切页、草稿保留、模拟 90 秒收尾和系统减弱动效。窄屏无横向溢出。原型可离线使用，只为可见分钟变化或到期安排更新。

## Native follow-up · 原生验证方法

1. Start a session, reverse the action halfway through the light transition, and switch tabs quickly with the mouse and keyboard. Verify the final labels, selected control and accessibility state agree. 连续操作和快速反向时，最终画面、焦点与守候模型应一致。
2. Repeat in light and dark appearance and with Reduce Motion enabled. The tab, keyboard focus, timer and active state should remain clear in each configuration. 在减弱动态效果下，保留全部操作和可读状态。
3. On a graphical Mac, record the current and proposed versions in Instruments using the same session, display refresh rate and interaction sequence. Inspect input-to-visible feedback, frame intervals and hitches during the transition. Measure CPU, physical footprint and wakeups again after the panel closes. Mac 恢复后分别测转场与静止两段，记录机器、刷新率和 Instruments 数据，再决定是否移植。
