; # x-z80mc -- the Z80 Membership Card on the network, on x-lang
;
; ## z80mc/page.x -- the watchers' page
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; One page, no input: it opens a WebSocket at /socket on the host that
; served it (wss when that was https).  A binary message is the card's
; bytes, a text message the bridge's state (z80mc/bridge bridge-status).  A
; socket that closes is opened again; the bridge then sends what it keeps,
; so the page starts over.
;
; The bytes drive a terminal of 80 columns and 24 rows, with the lines that
; leave its top kept above it.  The page is one of three terminals, the
; reader's choice, as nothing in the bytes says which the card's software
; was set up for:
;
;   ansi   VT100 and ANSI X3.64: ESC [ sequences, a scrolling region,
;          bold, underline, reverse and the eight colours
;   vt52   VT52 with the Heath H19's additions
;   adm    ADM-3A with TeleVideo's additions
;
; The page keeps the bytes it was sent, the last half megabyte, and plays
; them again when the reader changes terminal.  The card's text is 7-bit, so
; the high bit is dropped.
;
; The text holds no double quote and no backslash.

(module z80mc/page)

(def page-text "<!doctype html><html lang=en><head><meta charset=utf-8><meta name=viewport content='width=device-width,initial-scale=1'><title>Z80 Membership Card</title>
<style>
:root{--bg:#0c0e0c;--panel:#141714;--line:#272c27;--ink:#c9d1c9;--dim:#7f8b7f;--scr:#050705;--fg:#3dff74;--glow:rgba(61,255,116,.32)}
body.amber{--fg:#ffb400;--glow:rgba(255,180,0,.32)}
body.white{--fg:#e9e9e2;--glow:rgba(233,233,226,.22)}
*{box-sizing:border-box}
html,body{margin:0;height:100%;background:var(--bg);color:var(--ink)}
body{display:flex;flex-direction:column;font:14px/1.4 system-ui,-apple-system,Segoe UI,Roboto,sans-serif}
a{color:var(--fg)}
header{display:flex;flex-wrap:wrap;align-items:baseline;gap:4px 14px;padding:10px 16px 6px}
h1{margin:0;font-size:17px;font-weight:600;letter-spacing:.02em}
header p{margin:0;color:var(--dim);font-size:13px}
#chips,#tools{display:flex;flex-wrap:wrap;align-items:center;gap:6px;padding:4px 16px}
#tools{padding-bottom:10px;border-bottom:1px solid var(--line)}
.chip{padding:2px 9px;border:1px solid var(--line);border-radius:999px;background:var(--panel);color:var(--dim);font-size:12px;white-space:nowrap}
.chip b{color:var(--ink);font-weight:500}
#dot{display:inline-block;width:8px;height:8px;margin-right:6px;border-radius:50%;background:#a33}
.live #dot{background:var(--fg);box-shadow:0 0 6px var(--fg)}
button,select{height:28px;padding:0 10px;border:1px solid var(--line);border-radius:6px;background:var(--panel);color:var(--ink);font:inherit;font-size:12px;cursor:pointer}
button:hover,select:hover{border-color:var(--dim)}
button.on{border-color:var(--fg);color:var(--fg)}
.sw{width:28px;padding:0}.sw i{display:inline-block;width:12px;height:12px;border-radius:50%;vertical-align:middle}
.gap{flex:1}
label{color:var(--dim);font-size:12px}
#wrap{flex:1;min-height:0;overflow:auto;background:var(--scr)}
#tty{width:max-content;margin:0 auto;padding:12px;font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,Liberation Mono,monospace;line-height:1.25;color:var(--fg);text-shadow:0 0 5px var(--glow);white-space:pre}
#hist div,#scr div{height:1.25em}
#hist{opacity:.72}
#hist:not(:empty){border-bottom:1px dashed var(--line);margin-bottom:.3em;padding-bottom:.3em}
.cur{background:var(--fg);color:var(--scr);text-shadow:none;animation:blink 1.1s steps(1) infinite}
.idle .cur{animation:none;background:none;color:inherit;outline:1px solid var(--fg);outline-offset:-1px}
@keyframes blink{50%{background:none;color:inherit}}
#probe{position:absolute;visibility:hidden;font:20px ui-monospace,SFMono-Regular,Menlo,Consolas,Liberation Mono,monospace;white-space:pre}
#about{display:none;position:fixed;top:0;right:0;bottom:0;width:min(440px,100%);overflow:auto;padding:18px 20px;background:var(--panel);border-left:1px solid var(--line);box-shadow:-12px 0 30px rgba(0,0,0,.5)}
#about.open{display:block}
#about h2{margin:0 0 10px;font-size:16px}
#about h3{margin:18px 0 4px;font-size:13px;color:var(--fg);font-weight:600}
#about p{margin:0 0 8px;color:var(--ink)}
#about button{float:right}
@media (prefers-reduced-motion:reduce){.cur{animation:none}}
@media (max-width:600px){header{padding:8px 10px 4px}#chips,#tools{padding:4px 10px}#tools{padding-bottom:8px}#tty{padding:6px}.wide{display:none}}
</style></head>
<body class=idle><header><h1>Z80 Membership Card</h1><p>A real Z80 computer running CP/M, live. You can watch; you cannot type.</p></header>
<div id=chips><span class=chip><span id=dot></span><b id=s>connecting</b></span><span class=chip id=c-quiet>no output yet</span><span class=chip id=c-con>console <b>?</b></span><span class=chip id=c-watch>watching <b>?</b></span><span class=chip id=c-baud><b>?</b> baud</span></div>
<div id=tools><label for=term>Terminal</label><select id=term><option value=ansi>VT100 / ANSI</option><option value=vt52>VT52 / H19</option><option value=adm>ADM-3A / TeleVideo</option></select>
<button id=smaller title='Smaller text'>A-</button><button id=fit class=on title='Fit the 80 columns to the window'>Fit</button><button id=bigger title='Larger text'>A+</button>
<button class=sw data-theme=green title=Green><i style='background:#3dff74'></i></button><button class=sw data-theme=amber title=Amber><i style='background:#ffb400'></i></button><button class=sw data-theme=white title=White><i style='background:#e9e9e2'></i></button>
<span class=gap></span><button id=copy class=wide>Copy screen</button><button id=save>Download session</button><button id=full class=wide>Full screen</button><button id=info>About</button></div>
<div id=wrap><div id=tty><div id=hist></div><div id=scr></div></div></div><span id=probe>MMMMMMMMMM</span>
<aside id=about><button id=close>Close</button><h2>What you are watching</h2>
<p>This is the serial console of a <a href='https://sunrise-ev.com/z80.htm'>Z80 Membership Card</a>, a Z80 computer designed by Lee Hart that fits in an Altoids tin. It is a real card, not an emulator.</p>
<h3>The machine</h3><p>A Z80 processor with the Z80-SIO expansion card, which adds a serial port and an SD card. It starts in its monitor ROM and boots CP/M 2.2 from the SD card.</p>
<h3>How it gets here</h3><p>The card's serial port is wired to a Raspberry Pi. A small bridge reads the port and sends every byte to this page, which draws it as a terminal plugged into the card would: 80 columns, 24 rows.</p>
<h3>Watch only</h3><p>Nothing on this page reaches the card. Only its owner can type. When the screen is still, nobody is at the keyboard.</p>
<h3>The terminal</h3><p>Old software draws its screens with control codes, and different terminals used different codes. If a program's screen looks scrambled, try another choice under Terminal.</p>
<h3>The bridge</h3><p><a href='https://github.com/jonruttan/x-z80mc'>x-z80mc</a>, written in x.</p></aside>
<script>
function $(i){return document.getElementById(i);}
var W=80,H=24,KEEP=5000,NL=String.fromCharCode(10),PAL=['#1a1a1a','#e5534b','#57c96b','#d9c04a','#6c8cff','#d06bd0','#52c7c7','#dddddd'];
var scr,cx,cy,attr,rtop,rbot,st,par,num,priv,sx,sy,sa,wrapn,curon,tmp,hist,pend,dirty=[],all,wipe,lasty=0;
var raw=[],rawn=0,term='ansi',theme='green',size=0,ws=null,due=false,heard=0,first=true,rows=[];
function row(){var c=[],a=[];for(var i=0;i<W;i++){c.push(' ');a.push(0);}return{c:c,a:a};}
function reset(){scr=[];for(var i=0;i<H;i++)scr.push(row());cx=0;cy=0;attr=0;rtop=0;rbot=H-1;st=0;par=[];num=-1;priv=false;sx=0;sy=0;sa=0;wrapn=false;curon=true;tmp=0;hist=[];pend=[];all=true;wipe=true;}
function text(r){var s=r.c.join(''),n=s.length;while(n>0&&s.charAt(n-1)==' ')n--;return s.substring(0,n);}
function up1(){var r=scr.splice(rtop,1)[0];if(rtop==0&&rbot==H-1){var t=text(r);hist.push(t);pend.push(t);if(hist.length>KEEP)hist.shift();}scr.splice(rbot,0,row());all=true;}
function down1(){scr.splice(rbot,1);scr.splice(rtop,0,row());all=true;}
function lf(){wrapn=false;if(cy==rbot)up1();else if(cy<H-1){dirty[cy]=true;cy++;}}
function ri(){wrapn=false;if(cy==rtop)down1();else if(cy>0){dirty[cy]=true;cy--;}}
function go(x,y){dirty[cy]=true;cx=x<0?0:x>W-1?W-1:x;cy=y<0?0:y>H-1?H-1:y;wrapn=false;}
function wipeLine(y,a,b){var r=scr[y];for(var i=a;i<b;i++){r.c[i]=' ';r.a[i]=0;}dirty[y]=true;}
function wipeRows(a,b){for(var y=a;y<b;y++)wipeLine(y,0,W);}
function toEnd(){wipeLine(cy,cx,W);wipeRows(cy+1,H);}
function clear(){wipeRows(0,H);go(0,0);}
function insLines(n){if(cy<rtop||cy>rbot)return;for(;n>0;n--){scr.splice(rbot,1);scr.splice(cy,0,row());}all=true;}
function delLines(n){if(cy<rtop||cy>rbot)return;for(;n>0;n--){scr.splice(cy,1);scr.splice(rbot,0,row());}all=true;}
function insChars(n){var r=scr[cy];for(;n>0;n--){r.c.splice(cx,0,' ');r.a.splice(cx,0,0);r.c.pop();r.a.pop();}dirty[cy]=true;}
function delChars(n){var r=scr[cy];for(;n>0;n--){r.c.splice(cx,1);r.a.splice(cx,1);r.c.push(' ');r.a.push(0);}dirty[cy]=true;}
function draw(b){if(wrapn){cx=0;lf();}var r=scr[cy];r.c[cx]=String.fromCharCode(b);r.a[cx]=attr;dirty[cy]=true;if(cx==W-1)wrapn=true;else cx++;}
function save(){sx=cx;sy=cy;sa=attr;}
function restore(){go(sx,sy);attr=sa;}
function ctl(b){
if(b==13){go(0,cy);return;}
if(b==10){lf();return;}
if(b==8){if(cx>0)go(cx-1,cy);return;}
if(b==9){go((cx&~7)+8,cy);return;}
if(b==27){st=1;return;}
if(term=='adm'){if(b==11)go(cx,cy-1);else if(b==12)go(cx+1,cy);else if(b==26)clear();else if(b==30)go(0,0);return;}
if(b==11||b==12)lf();}
function P(i,d){return par[i]>0?par[i]:d;}
function sgr(){for(var i=0;i<par.length;i++){var p=par[i]<0?0:par[i];
if(p==0)attr=0;else if(p==1)attr|=1;else if(p==4)attr|=2;else if(p==7)attr|=4;else if(p==22)attr&=~1;else if(p==24)attr&=~2;else if(p==27)attr&=~4;
else if(p>=30&&p<=37)attr=(attr&~240)|((p-29)<<4);else if(p==39)attr&=~240;
else if(p>=40&&p<=47)attr=(attr&~3840)|((p-39)<<8);else if(p==49)attr&=~3840;
else if(p>=90&&p<=97)attr=(attr&~240)|((p-89)<<4)|1;}}
function csi(b){var c=String.fromCharCode(b),n=P(0,1),p=par[0]>0?par[0]:0,i;
if(priv){if((c=='h'||c=='l')&&par[0]==25)curon=c=='h';return;}
if(c=='A')go(cx,cy-n);else if(c=='B')go(cx,cy+n);else if(c=='C')go(cx+n,cy);else if(c=='D')go(cx-n,cy);
else if(c=='E')go(0,cy+n);else if(c=='F')go(0,cy-n);else if(c=='G')go(n-1,cy);else if(c=='d')go(cx,n-1);
else if(c=='H'||c=='f')go(P(1,1)-1,n-1);
else if(c=='J'){if(p==0)toEnd();else if(p==1){wipeRows(0,cy);wipeLine(cy,0,cx+1);}else wipeRows(0,H);}
else if(c=='K'){if(p==0)wipeLine(cy,cx,W);else if(p==1)wipeLine(cy,0,cx+1);else wipeLine(cy,0,W);}
else if(c=='L')insLines(n);else if(c=='M')delLines(n);else if(c=='P')delChars(n);else if(c=='@')insChars(n);
else if(c=='X')wipeLine(cy,cx,Math.min(W,cx+n));
else if(c=='S'){for(i=0;i<n&&i<H;i++)up1();}else if(c=='T'){for(i=0;i<n&&i<H;i++)down1();}
else if(c=='m')sgr();
else if(c=='r'){rtop=P(0,1)-1;rbot=P(1,H)-1;if(rbot>H-1)rbot=H-1;if(rtop>=rbot){rtop=0;rbot=H-1;}go(0,0);}
else if(c=='s')save();else if(c=='u')restore();}
function esc(b){var c=String.fromCharCode(b);st=0;
if(b<32){ctl(b);return;}
if(term=='ansi'){
if(c=='['){st=2;par=[];num=-1;priv=false;}else if(c==']')st=8;
else if(c=='('||c==')'||c=='#'||c=='*'||c=='+')st=7;
else if(c=='7')save();else if(c=='8')restore();
else if(c=='D')lf();else if(c=='M')ri();else if(c=='E'){go(0,cy);lf();}
else if(c=='c'){attr=0;rtop=0;rbot=H-1;curon=true;clear();}
return;}
if(term=='vt52'){
if(c=='A')go(cx,cy-1);else if(c=='B')go(cx,cy+1);else if(c=='C')go(cx+1,cy);else if(c=='D')go(cx-1,cy);
else if(c=='H')go(0,0);else if(c=='I')ri();else if(c=='J')toEnd();else if(c=='K')wipeLine(cy,cx,W);
else if(c=='Y')st=3;else if(c=='E')clear();
else if(c=='L'){insLines(1);go(0,cy);}else if(c=='M'){delLines(1);go(0,cy);}else if(c=='N')delChars(1);
else if(c=='p')attr|=4;else if(c=='q')attr&=~4;else if(c=='j')save();else if(c=='k')restore();
else if(c=='x'||c=='y')st=7;
return;}
if(c=='=')st=5;else if(c=='T'||c=='t')wipeLine(cy,cx,W);else if(c=='Y'||c=='y')toEnd();
else if(c=='*'||c==':'||c=='+'||c==';')clear();
else if(c=='E')insLines(1);else if(c=='R')delLines(1);else if(c=='Q')insChars(1);else if(c=='W')delChars(1);
else if(c=='j')ri();else if(c=='G')st=9;}
function put(b){b&=127;
if(st==0){if(b<32)ctl(b);else if(b<127)draw(b);return;}
if(st==1){esc(b);return;}
if(st==2){
if(b<32){ctl(b);if(b!=27)st=2;return;}
if(b>=48&&b<=57){num=(num<0?0:num)*10+b-48;return;}
if(b==59){par.push(num);num=-1;return;}
if(b>=60&&b<=63){priv=true;return;}
if(b>=64&&b<127){par.push(num);st=0;csi(b);}
return;}
if(st==3||st==5){tmp=b-32;st++;return;}
if(st==4||st==6){st=0;go(b-32,tmp);return;}
if(st==7){st=0;return;}
if(st==8){if(b==7)st=0;else if(b==27)st=7;return;}
if(st==9){st=0;if(b==52)attr|=4;else if(b==48)attr=0;}}
function paint(y){var el=rows[y],r=scr[y],i=0;el.textContent='';
while(i<W){var a=r.a[i],cur=curon&&y==cy&&i==cx,j=i+1;
if(!cur)while(j<W&&r.a[j]==a&&!(curon&&y==cy&&j==cx))j++;
var s=r.c.slice(i,j).join('');
if(a==0&&!cur)el.appendChild(document.createTextNode(s));
else{var sp=document.createElement('span');sp.textContent=s;
if(cur)sp.className='cur';
else{var f=(a>>4)&15,g=(a>>8)&15,fg=f?PAL[f-1]:'',bg=g?PAL[g-1]:'';
if(a&4){var t=fg||'var(--fg)';fg=bg||'var(--scr)';bg=t;sp.style.textShadow='none';}
if(fg)sp.style.color=fg;if(bg)sp.style.background=bg;}
if(a&1)sp.style.fontWeight='bold';if(a&2)sp.style.textDecoration='underline';
el.appendChild(sp);}
i=j;}}
function show(){due=false;var w=$('wrap'),h=$('hist'),end=w.scrollHeight-w.scrollTop-w.clientHeight<40,y;
if(wipe){h.textContent='';wipe=false;}
if(pend.length){var f=document.createDocumentFragment();
for(y=Math.max(0,pend.length-KEEP);y<pend.length;y++){var d=document.createElement('div');d.textContent=pend[y];f.appendChild(d);}
h.appendChild(f);pend=[];while(h.childNodes.length>KEEP)h.removeChild(h.firstChild);}
for(y=0;y<H;y++)if(all||dirty[y]||y==cy||y==lasty){paint(y);dirty[y]=false;}
all=false;lasty=cy;if(end)w.scrollTop=w.scrollHeight;}
function later(){if(!due){due=true;requestAnimationFrame(show);}}
function feed(a){for(var i=0;i<a.length;i++)put(a[i]);later();}
function replay(){reset();for(var i=0;i<raw.length;i++)feed(raw[i]);later();}
function keep(a){raw.push(a);rawn+=a.length;while(rawn>524288&&raw.length>1)rawn-=raw.shift().length;}
function screenText(){var out=[];for(var y=0;y<H;y++)out.push(text(scr[y]));while(out.length>1&&out[out.length-1]=='')out.pop();return out.join(NL);}
function chip(id,html){$(id).innerHTML=html;}
function told(o){
chip('c-baud','<b>'+Number(o.baud)+'</b> baud');
chip('c-watch','watching <b>'+Number(o.watchers)+'</b>');
chip('c-con',o.console?'<b>someone is at the keyboard</b>':'nobody at the keyboard');
heard=o.quiet>=0?Date.now()-o.quiet*1000:0;quiet();}
function quiet(){var t='no output yet';
if(heard){var n=Math.floor((Date.now()-heard)/1000);
if(n<3)t='<b>output now</b>';else if(n<60)t='quiet for <b>'+n+' s</b>';else if(n<3600)t='quiet for <b>'+Math.floor(n/60)+' min</b>';
else t='quiet for <b>'+Math.floor(n/3600)+' h '+Math.floor(n%3600/60)+' min</b>';}
chip('c-quiet',t);}
function state(t,live){$('s').textContent=t;document.body.classList.toggle('live',live);document.body.classList.toggle('idle',!live);}
function connect(){ws=new WebSocket((location.protocol=='https:'?'wss://':'ws://')+location.host+'/socket');ws.binaryType='arraybuffer';
ws.onopen=function(){raw=[];rawn=0;first=true;reset();later();state('live',true);};
ws.onmessage=function(m){
if(typeof m.data=='string'){try{told(JSON.parse(m.data));}catch(e){}return;}
var a=new Uint8Array(m.data);if(a.length)keep(a);feed(a);if(!first){heard=Date.now();quiet();}first=false;};
ws.onclose=function(){state('reconnecting',false);setTimeout(connect,3000);};}
function fit(){var w=$('wrap'),cw=$('probe').getBoundingClientRect().width/200,pad=w.clientWidth<=600?12:24;
var f=Math.min((w.clientWidth-pad)/W/cw,(w.clientHeight-pad)/H/1.25);
f=Math.floor(f*10)/10;if(f>30)f=30;if(f<5)f=5;
$('tty').style.fontSize=(size||f)+'px';$('fit').className=size?'':'on';return f;}
function pref(k,v){try{if(v===undefined)return localStorage.getItem('z80mc-'+k);localStorage.setItem('z80mc-'+k,v);}catch(e){}return null;}
function setTheme(t){theme=t;document.body.classList.remove('green','amber','white');document.body.classList.add(t);
var b=document.querySelectorAll('.sw');for(var i=0;i<b.length;i++)b[i].classList.toggle('on',b[i].getAttribute('data-theme')==t);pref('theme',t);}
function setSize(n){size=n<5?5:n>40?40:n;pref('size',String(size));fit();}
function flash(el,t){var was=el.textContent;el.textContent=t;setTimeout(function(){el.textContent=was;},1200);}
function start(){var s=$('scr'),i;for(i=0;i<H;i++){var d=document.createElement('div');s.appendChild(d);rows.push(d);}
var t=pref('term');if(t=='ansi'||t=='vt52'||t=='adm')term=t;$('term').value=term;
t=pref('theme');setTheme(t=='amber'||t=='white'?t:'green');
t=parseFloat(pref('size'));if(t>0)size=t;
reset();fit();later();
$('term').onchange=function(){term=this.value;pref('term',term);replay();};
$('smaller').onclick=function(){setSize(Math.round(size||fit())-1);};
$('bigger').onclick=function(){setSize(Math.round(size||fit())+1);};
$('fit').onclick=function(){size=0;pref('size','0');fit();};
var b=document.querySelectorAll('.sw');for(i=0;i<b.length;i++)b[i].onclick=function(){setTheme(this.getAttribute('data-theme'));};
$('copy').onclick=function(){var el=this;if(navigator.clipboard)navigator.clipboard.writeText(screenText()).then(function(){flash(el,'Copied');},function(){flash(el,'Not allowed');});else flash(el,'Not available');};
$('save').onclick=function(){var u=URL.createObjectURL(new Blob([hist.concat([screenText()]).join(NL)+NL],{type:'text/plain'})),a=document.createElement('a');
a.href=u;a.download='z80mc-session.txt';document.body.appendChild(a);a.click();a.remove();setTimeout(function(){URL.revokeObjectURL(u);},1000);};
$('full').onclick=function(){if(document.fullscreenElement)document.exitFullscreen();else if(document.documentElement.requestFullscreen)document.documentElement.requestFullscreen();};
$('info').onclick=function(){$('about').classList.toggle('open');};
$('close').onclick=function(){$('about').classList.remove('open');};
window.addEventListener('resize',fit);setInterval(quiet,1000);connect();}
start();
</script></body></html>
")

(provide z80mc/page page-text)
