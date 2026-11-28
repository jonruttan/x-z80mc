; # x-z80mc -- the Z80 Membership Card on the network, on x-lang
;
; ## z80mc/page.x -- the watchers' page
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; One page, no input: it opens a WebSocket at /socket on the host that
; served it (wss when that was https) and shows the bytes that arrive as a
; console would: CR, LF, backspace and tab moved by, printable ASCII placed,
; the rest dropped, the last 2000 lines kept.  A socket that closes is
; opened again; the bridge then sends what it keeps, so the page starts over.
; The text holds no double quote and no backslash.

(module z80mc/page)

(def page-text "<!doctype html><html><head><meta charset=utf-8><meta name=viewport content='width=device-width,initial-scale=1'><title>Z80 Membership Card</title>
<style>html,body{margin:0;height:100%;background:#111;color:#3f6}body{display:flex;flex-direction:column;font:14px/1.25 ui-monospace,Menlo,Consolas,monospace}#bar{padding:6px 10px;background:#1c1c1c;color:#9a9}#t{flex:1;margin:0;padding:10px;overflow:auto;white-space:pre}</style></head>
<body><div id=bar>Z80 Membership Card: live serial console, watch only. <span id=s>connecting</span></div><pre id=t></pre><script>
var t=document.getElementById('t'),s=document.getElementById('s'),lines=[''],col=0,ws=null,due=false;
function put(b){var i=lines.length-1,l=lines[i];
if(b==10){lines.push('');col=0;if(lines.length>2000)lines.shift();return;}
if(b==13){col=0;return;}
if(b==8){if(col>0)col--;return;}
if(b==9){do{put(32);}while(col%8);return;}
b=b&127;if(b<32||b==127)return;
while(l.length<col)l+=' ';
lines[i]=l.substring(0,col)+String.fromCharCode(b)+l.substring(col+1);col++;}
function show(){due=false;var end=t.scrollHeight-t.scrollTop-t.clientHeight<30;
t.textContent=lines.join(String.fromCharCode(10));if(end)t.scrollTop=t.scrollHeight;}
function connect(){ws=new WebSocket((location.protocol=='https:'?'wss://':'ws://')+location.host+'/socket');ws.binaryType='arraybuffer';
ws.onopen=function(){lines=[''];col=0;s.textContent='live';show();};
ws.onmessage=function(m){if(typeof m.data=='string')return;var a=new Uint8Array(m.data);for(var i=0;i<a.length;i++)put(a[i]);
if(!due){due=true;requestAnimationFrame(show);}};
ws.onclose=function(){s.textContent='disconnected, retrying';setTimeout(connect,3000);};}
connect();
</script></body></html>
")

(provide z80mc/page page-text)
