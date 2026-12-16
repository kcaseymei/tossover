---
template: sheet
theme: shadcn
mode: light
cols: 1
title: TossOver · 30 秒宣传片
subtitle: 你选了 C · Flight。新版用黑底，场景改成给客户回信解释账单。
lang: zh
---

## A 选片室

```html
<section id="screening" aria-label="TossOver 选片室">
<style>
#screening { color:inherit; margin:0 auto; width:min(100%,112vh,1150px); min-width:0; font:inherit }
#screening * { box-sizing:border-box }
#screening video { width:100%; max-height:none; display:block; aspect-ratio:16/9; border-radius:12px; background:#000; object-fit:contain }
#screening video[hidden] { display:none }
#screening .choicebar { display:grid; grid-template-columns:repeat(4,minmax(0,1fr)); gap:10px; margin-bottom:14px }
#screening button { font:inherit; font-size:14px; border:1px solid #df824d80; color:inherit; padding:7px 13px; border-radius:9px; background:none; text-align:left; cursor:pointer; line-height:1.5 }
#screening button:hover { border-color:#ac481c; background:#d2651c10 }
#screening button:focus-visible { outline:3px solid #dc6a30; outline-offset:2px }
#screening .choicebar button[aria-pressed=true] { border-color:#be521d; box-shadow:0 0 0 1px inset #be521d; background:#df682312 }
#screening button strong { display:block; font-size:16px }
#screening button small { display:block; font-size:13px; opacity:.8 }
#screening nav { display:flex; flex-wrap:wrap; align-items:center; gap:7px; margin-top:14px }
#screening nav a { margin-left:auto; text-decoration:underline; color:inherit; font-size:14px }
#screening nav button { font-size:13px; padding:5px 10px; font-variant-numeric:tabular-nums }
#screening output { font-size:14px; display:block }
@media(max-width:700px){
  .am-sheet, .am-frame, .am-grid, .am-grid>.am-panel, .am-panel-body { min-width:0!important; width:100%!important; max-width:100%!important; box-sizing:border-box }
  .am-grid { display:flex!important; flex-direction:column; align-items:stretch }
  .am-sheet { padding:62px 10px 16px!important; margin:0!important }
  .am-panel-body { padding:9px!important }
  .am-toolbar { top:10px!important; right:10px!important; max-width:calc(100vw - 20px)!important; overflow-x:auto }
  #screening { width:calc(100vw - 42px); max-width:100% }
  #screening video { min-width:0; max-width:100%; height:auto }
  #screening button small { display:none }
  #screening button strong { font-size:13px; text-align:center }
  #screening .choicebar button { padding:7px 1px }
  #screening .choicebar { grid-template-columns:repeat(2,minmax(0,1fr)); gap:5px }
  #screening nav a { margin:0 }
}
</style>
<div class="choicebar" role="group" aria-label="切换版本">
<button type="button" aria-pressed="true"><strong>Flight · 黑底新版</strong><small>对照用量，起草账单回复</small></button>
<button type="button" aria-pressed="false"><strong>C · Flight 原版</strong><small>橙底，分析注册量下滑</small></button>
<button type="button" aria-pressed="false"><strong>A · Follow</strong><small>横向跟拍，从报表移到邮件</small></button>
<button type="button" aria-pressed="false"><strong>B · Anchor</strong><small>左边切换来源，右边托盘收卡片</small></button>
</div>
<video controls playsinline preload="metadata" aria-label="Flight 黑底账单版" poster="../promo/report-30s/renders/flight-billing.jpg" src="../promo/report-30s/renders/tossover-flight-billing.mp4"></video>
<video controls playsinline preload="metadata" aria-label="C 下方并排" hidden poster="../promo/report-30s/renders/flight.jpg" src="../promo/report-30s/renders/tossover-flight.mp4"></video>
<video controls playsinline preload="metadata" aria-label="A 横向跟拍" hidden poster="../promo/report-30s/renders/follow.jpg" src="../promo/report-30s/renders/tossover-follow.mp4"></video>
<video controls playsinline preload="metadata" aria-label="B 右侧托盘" hidden poster="../promo/report-30s/renders/anchor.jpg" src="../promo/report-30s/renders/tossover-anchor.mp4"></video>
<nav aria-label="跳转到镜头">
<button type="button" data-sec="0">从头看</button>
<button type="button" data-sec="1.5">01.5 邮件</button>
<button type="button" data-sec="4">04 复制文字</button>
<button type="button" data-sec="7">07 批注</button>
<button type="button" data-sec="11">11 收图表</button>
<button type="button" data-sec="15">15 交给 AI</button>
<button type="button" data-sec="21">21 新托盘</button>
<button type="button" data-sec="24">24 纸飞机</button>
<button type="button" data-sec="25">25 片尾</button>
<a href="../promo/report-30s/renders/tossover-flight-billing.mp4" download>下载黑底新版</a>
</nav>
<output aria-live="polite"></output>

</section>
```

## B 回看关键动作

第 7 秒看批注逐字输入。第 11 秒看用量超过套餐额度。第 15 秒看邮件和图表进入同一个 AI 草稿。
