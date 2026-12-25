(function(){let e=document.createElement(`link`).relList;if(e&&e.supports&&e.supports(`modulepreload`))return;for(let e of document.querySelectorAll(`link[rel="modulepreload"]`))t(e);new MutationObserver(e=>{for(let n of e)if(n.type===`childList`)for(let e of n.addedNodes)e.tagName===`LINK`&&e.rel===`modulepreload`&&t(e)}).observe(document,{childList:!0,subtree:!0});function t(e){var t;if(e.ep)return;e.ep=!0;let n=(t={},e.integrity&&(t.integrity=e.integrity),e.referrerPolicy&&(t.referrerPolicy=e.referrerPolicy),t.credentials=e.crossOrigin===`use-credentials`?`include`:e.crossOrigin===`anonymous`?`omit`:`same-origin`,t);fetch(e.href,n)}})();function e(e){let t=[],n=0;for(let r of e.split(/\r?\n/)){let e=(r.split(`//`)[0]??``).trim();if(e!==``)for(let r of e.split(/\s+/)){if(r.startsWith(`@`)){n=parseInt(r.slice(1),16);continue}let e=r.replace(/^0x/i,``).replace(/_/g,``);if(!/^[0-9a-fA-F]+$/.test(e))throw Error(`hex: bad token "${r}"`);for(;t.length<n;)t.push(0);t[n]=parseInt(e,16)>>>0,n++}}return Uint32Array.from(t,e=>(e??0)>>>0)}function t(e,t){let n=32-t;return e<<n>>n}function n(e,t,n){let r=t-n+1;return e>>>n&(1<<r)-1}function r(e,r){let i=0;switch(r){case 0:i=t(n(e,31,20),12);break;case 1:i=t(n(e,31,25)<<5|n(e,11,7),12);break;case 2:i=t(n(e,31,31)<<12|n(e,7,7)<<11|n(e,30,25)<<5|n(e,11,8)<<1,13);break;case 3:i=t(n(e,31,31)<<20|n(e,19,12)<<12|n(e,20,20)<<11|n(e,30,21)<<1,21);break;case 4:i=e>>>12<<12;break;default:i=0}return i>>>0}var i={R:51,I_ALU:19,LOAD:3,STORE:35,BRANCH:99,JAL:111,JALR:103,LUI:55,AUIPC:23},a={I:0,S:1,B:2,J:3,U:4},o={PLUS4:0,TARGET:1,JALR:2},s=e=>`0x`+(e>>>0).toString(16),c=e=>`x`+e;function l(e,t){let n=e&127,i=e>>>7&31,o=e>>>12&7,l=e>>>15&31,u=e>>>20&31,d=e>>>25,f=r(e,a.I)|0,p=r(e,a.S)|0;switch(n){case 51:{let e={0:`add`,512:`sub`,1:`sll`,2:`slt`,3:`sltu`,4:`xor`,5:`srl`,517:`sra`,6:`or`,7:`and`}[(d===32?512:d===0?0:-1e3)+o];return e?`${e} ${c(i)}, ${c(l)}, ${c(u)}`:`unknown`}case 19:return o===1?d===0?`slli ${c(i)}, ${c(l)}, ${u}`:`unknown`:o===5?d===0?`srli ${c(i)}, ${c(l)}, ${u}`:d===32?`srai ${c(i)}, ${c(l)}, ${u}`:`unknown`:`${[`addi`,``,`slti`,`sltiu`,`xori`,``,`ori`,`andi`][o]??``} ${c(i)}, ${c(l)}, ${f}`;case 3:{let e=[`lb`,`lh`,`lw`,``,`lbu`,`lhu`,``,``][o]??``;return e?`${e} ${c(i)}, ${f}(${c(l)})`:`unknown`}case 35:{let e=[`sb`,`sh`,`sw`,``,``,``,``,``][o]??``;return e?`${e} ${c(u)}, ${p}(${c(l)})`:`unknown`}case 99:{let n=[`beq`,`bne`,``,``,`blt`,`bge`,`bltu`,`bgeu`][o]??``,i=t+r(e,a.B)>>>0;return n?`${n} ${c(l)}, ${c(u)}, ${s(i)}`:`unknown`}case 111:return`jal ${c(i)}, ${s(t+r(e,a.J)>>>0)}`;case 103:return o===0?`jalr ${c(i)}, ${f}(${c(l)})`:`unknown`;case 55:return`lui ${c(i)}, ${s(e>>>12)}`;case 23:return`auipc ${c(i)}, ${s(e>>>12)}`;case 15:return`fence`;case 115:return e===115?`ecall`:e===1048691?`ebreak`:`unknown (system)`;default:return`unknown`}}var u=1024,d={zero:0,ra:1,sp:2,gp:3,tp:4,t0:5,t1:6,t2:7,s0:8,fp:8,s1:9,a0:10,a1:11,a2:12,a3:13,a4:14,a5:15,a6:16,a7:17,s2:18,s3:19,s4:20,s5:21,s6:22,s7:23,s8:24,s9:25,s10:26,s11:27,t3:28,t4:29,t5:30,t6:31},f=class extends Error{},p=e=>{throw new f(e)};function m(e){let t=!1;for(let n=0;n<e.length;n++){let r=e[n];if(r===`'`&&e[n-1]!==`\\`&&(t=!t),!t&&(r===`#`||r===`/`&&e[n+1]===`/`))return e.slice(0,n)}return e}function h(e){let t=[],n=``,r=0,i=!1;for(let a=0;a<e.length;a++){let o=e[a];o===`'`&&e[a-1]!==`\\`&&(i=!i),!i&&o===`(`&&r++,!i&&o===`)`&&r--,!i&&r===0&&o===`,`?(t.push(n.trim()),n=``):n+=o}return n.trim()!==``&&t.push(n.trim()),t}function g(e,t,n=!1){let r=e.trim();r===``&&p(`missing value`);let i=0,a=!1,o=()=>{for(;r[i]===` `;)i++;if(r[i]===`-`)return i++,-o();if(r[i]===`+`)return i++,o();if(r[i]===`(`){i++;let e=s();for(;r[i]===` `;)i++;return r[i]!==`)`&&p(`missing ) in "${r}"`),i++,e}if(r.startsWith(`%hi(`,i)||r.startsWith(`%lo(`,i)){let e=r[i+1]===`h`;i+=4;let t=s();return r[i]!==`)`&&p(`missing ) in "${r}"`),i++,e?t+2048>>>12&0xfffff:(t&4095)<<20>>20}if(r[i]===`'`){let e=r[i+1],t=3;if(e===`\\`){let n=r[i+2];(e=n===void 0?void 0:{n:`
`,r:`\r`,t:`	`,0:`\0`,"\\":`\\`,"'":`'`,'"':`"`}[n])===void 0&&p(`bad escape in ${r}`),t=4}return(r[i+t-1]!==`'`||e===void 0)&&p(`bad character literal in ${r}`),i+=t,e.charCodeAt(0)}let e=/^(0x[0-9a-fA-F_]+|0b[01_]+|[0-9]+|[A-Za-z_.$][A-Za-z0-9_.$]*)/.exec(r.slice(i));e||p(`bad value "${r}"`);let c=e[0];if(i+=c.length,/^[0-9]/.test(c)){let e=c.replace(/_/g,``);return e.startsWith(`0x`)||e.startsWith(`0X`)?parseInt(e.slice(2),16):e.startsWith(`0b`)?parseInt(e.slice(2),2):parseInt(e,10)}let l=t.get(c);if(l===void 0){if(n)return a=!0,0;p(`unknown symbol "${c}"`)}return l},s=()=>{let e=o();for(;;){for(;r[i]===` `;)i++;if(r[i]===`+`)i++,e+=o();else if(r[i]===`-`)i++,e-=o();else return e}},c=s();for(;r[i]===` `;)i++;return i<r.length&&p(`unexpected "${r.slice(i)}"`),a?null:c}function _(e){e===void 0&&p(`missing register`);let t=e.trim().toLowerCase(),n=/^x([0-9]|[12][0-9]|3[01])$/.exec(t);if(n)return Number(n[1]);let r=d[t];return r===void 0&&p(`"${e}" is not a register`),r}function v(e,t){e===void 0&&p(`missing memory operand`);let n=/^(.*)\(\s*([A-Za-z0-9]+)\s*\)$/.exec(e.trim());n||p(`expected offset(register), got "${e}"`);let r=n[1].trim();return{imm:r===``?0:g(r,t),rs:_(n[2])}}function y(e,t,n,r){return(!Number.isInteger(e)||e<t||e>n)&&p(`${r} ${e} out of range ${t} .. ${n}`),e}var b=(e,t,n,r,i,a)=>(e<<25|t<<20|n<<15|r<<12|i<<7|a)>>>0,x=(e,t,n,r,i)=>((y(e,-2048,2047,`immediate`)&4095)<<20|t<<15|n<<12|r<<7|i)>>>0,S=(e,t,n,r)=>{let i=y(e,-2048,2047,`offset`)&4095;return(i>>>5<<25|t<<20|n<<15|r<<12|(i&31)<<7|35)>>>0},C=(e,t,n,r)=>{y(e,-4096,4094,`branch offset`),e&1&&p(`branch target must be even`);let i=e&8191;return((i>>>12&1)<<31|(i>>>5&63)<<25|n<<20|t<<15|r<<12|(i>>>1&15)<<8|(i>>>11&1)<<7|99)>>>0},w=(e,t,n)=>(y(e,-524288,0xfffff,`upper immediate`),((e&0xfffff)<<12|t<<7|n)>>>0),T=(e,t)=>{y(e,-1048576,0xffffe,`jump offset`),e&1&&p(`jump target must be even`);let n=e&2097151;return((n>>>20&1)<<31|(n>>>1&1023)<<21|(n>>>11&1)<<20|(n>>>12&255)<<12|t<<7|111)>>>0},ee={add:[0,0],sub:[32,0],sll:[0,1],slt:[0,2],sltu:[0,3],xor:[0,4],srl:[0,5],sra:[32,5],or:[0,6],and:[0,7]},te={addi:0,slti:2,sltiu:3,xori:4,ori:6,andi:7},ne={slli:[0,1],srli:[0,5],srai:[32,5]},re={lb:0,lh:1,lw:2,lbu:4,lhu:5},ie={sb:0,sh:1,sw:2},ae={beq:0,bne:1,blt:4,bge:5,bltu:6,bgeu:7};function oe(e,t,n){if(e===`li`){let e=g(t[1]??``,n,!0);return e===null?2:function(e){let t=e|0;return t>=-2048&&t<=2047?1:t&4095?2:1}(e)}return e===`la`?2:e===`.word`?t.length:1}function se(e,t,n,r,i){let a=e=>t[e]??p(`missing operand ${e+1}`),o=e=>g(a(e),r),s=e=>o(e)-n,c=n=>{t.length!==n&&p(`${e} takes ${n} operand${n===1?``:`s`}`)};if(e in ee){c(3);let[n,r]=ee[e];return[b(n,_(t[2]),_(t[1]),r,_(t[0]),51)]}if(e in te)return c(3),[x(o(2),_(t[1]),te[e],_(t[0]),19)];if(e in ne){c(3);let[n,r]=ne[e];return[b(n,y(o(2),0,31,`shift amount`),_(t[1]),r,_(t[0]),19)]}if(e in re){c(2);let n=v(t[1],r);return[x(n.imm,n.rs,re[e],_(t[0]),3)]}if(e in ie){c(2);let n=v(t[1],r);return[S(n.imm,_(t[0]),n.rs,ie[e])]}if(e in ae)return c(3),[C(s(2),_(t[0]),_(t[1]),ae[e])];switch(e){case`lui`:return c(2),[w(o(1),_(t[0]),55)];case`auipc`:return c(2),[w(o(1),_(t[0]),23)];case`jal`:return t.length===1?[T(s(0),1)]:(c(2),[T(s(1),_(t[0]))]);case`jalr`:if(t.length===1)return[x(0,_(t[0]),0,1,103)];if(t.length===2){let e=v(t[1],r);return[x(e.imm,e.rs,0,_(t[0]),103)]}return c(3),[x(o(2),_(t[1]),0,_(t[0]),103)];case`fence`:return[0xff0000f];case`ecall`:return c(0),[115];case`ebreak`:return c(0),[1048691];case`nop`:return c(0),[x(0,0,0,0,19)];case`mv`:return c(2),[x(0,_(t[1]),0,_(t[0]),19)];case`not`:return c(2),[x(-1,_(t[1]),4,_(t[0]),19)];case`neg`:return c(2),[b(32,_(t[1]),0,0,_(t[0]),51)];case`seqz`:return c(2),[x(1,_(t[1]),3,_(t[0]),19)];case`snez`:return c(2),[b(0,_(t[1]),0,3,_(t[0]),51)];case`sltz`:return c(2),[b(0,0,_(t[1]),2,_(t[0]),51)];case`sgtz`:return c(2),[b(0,_(t[1]),0,2,_(t[0]),51)];case`beqz`:return c(2),[C(s(1),_(t[0]),0,0)];case`bnez`:return c(2),[C(s(1),_(t[0]),0,1)];case`blez`:return c(2),[C(s(1),0,_(t[0]),5)];case`bgez`:return c(2),[C(s(1),_(t[0]),0,5)];case`bltz`:return c(2),[C(s(1),_(t[0]),0,4)];case`bgtz`:return c(2),[C(s(1),0,_(t[0]),4)];case`bgt`:return c(3),[C(s(2),_(t[1]),_(t[0]),4)];case`ble`:return c(3),[C(s(2),_(t[1]),_(t[0]),5)];case`bgtu`:return c(3),[C(s(2),_(t[1]),_(t[0]),6)];case`bleu`:return c(3),[C(s(2),_(t[1]),_(t[0]),7)];case`j`:return c(1),[T(s(0),0)];case`jr`:return c(1),[x(0,_(t[0]),0,0,103)];case`ret`:return c(0),[x(0,1,0,0,103)];case`call`:return c(1),[T(s(0),1)];case`tail`:return c(1),[T(s(0),0)];case`li`:{c(2);let e=_(t[0]),n=o(1)|0,r=n+2048>>>12&0xfffff,a=(n&4095)<<20>>20;return i===1?n>=-2048&&n<=2047?[x(n,0,0,e,19)]:[w(r,e,55)]:[w(r,e,55),x(a,e,0,e,19)]}case`la`:{c(2);let e=_(t[0]),n=s(1),r=n+2048>>>12&0xfffff,i=(n&4095)<<20>>20;return[w(r,e,23),x(i,e,0,e,19)]}case`.word`:return t.map(e=>g(e,r)>>>0);default:return p(`unknown instruction "${e}"`)}}function E(e){let t=[],n=new Map,r=[],i=0;e.split(/\r?\n/).forEach((e,a)=>{let o=a+1;try{let t=m(e).trim();for(;;){let e=/^([A-Za-z_.$][A-Za-z0-9_.$]*)\s*:/.exec(t);if(!e)break;n.has(e[1])&&p(`"${e[1]}" is defined twice`),n.set(e[1],i),t=t.slice(e[0].length).trim()}if(t===``)return;let a=/^(\S+)\s*(.*)$/.exec(t),s=a[1].toLowerCase(),c=h(a[2]??``);if([`.text`,`.globl`,`.global`,`.section`,`.type`,`.size`,`.file`,`.option`].includes(s)){s===`.section`&&!/text/.test(c[0]??``)&&p(`only .text is supported (data memory cannot be preloaded)`);return}if((s===`.data`||s===`.bss`||s===`.rodata`)&&p(`${s} is not supported (data memory cannot be preloaded)`),s===`.equ`||s===`.set`){c.length!==2&&p(`${s} name, value`),n.set(c[0],g(c[1],n));return}s.startsWith(`.`)&&s!==`.word`&&p(`unsupported directive ${s}`);let l=oe(s,c,n);r.push({line:o,mn:s,ops:c,addr:i,size:l}),i+=4*l}catch(e){if(e instanceof f)t.push({line:o,msg:e.message});else throw e}});let a=[],o=[];for(let e of r)try{let t=se(e.mn,e.ops,e.addr,n,e.size);for(let n of t)a.push(n),o.push(e.line)}catch(n){if(n instanceof f){t.push({line:e.line,msg:n.message});for(let t=0;t<e.size;t++)a.push(0),o.push(e.line)}else throw n}return a.length>u&&t.push({line:0,msg:`program has ${a.length} words; instruction memory holds ${u}`}),t.sort((e,t)=>e.line-t.line),{words:Uint32Array.from(a),lines:o,errors:t}}function ce(e,t){let n=[];for(let r=0;r<e.length;r++){let i=(e[r]??0)>>>0,a=r*4,o=t(i,a),s=!1;try{let e=E(o);if(!(s=e.errors.length===0&&e.words.length===1&&e.words[0]===i)&&/^(b|jal )/.test(o)){let e=E(`nop
`.repeat(r)+o);s=e.errors.length===0&&e.words[r]===i}}catch{s=!1}let c=a.toString(16).padStart(3,`0`);n.push(s?`    ${o.padEnd(28)}# ${c}`:`    .word 0x${i.toString(16).padStart(8,`0`)}${` `.repeat(13)}# ${c}`)}return n.join(`
`)+`
`}var le=`http://www.w3.org/2000/svg`;function D(e,t={},n){let r=document.createElementNS(le,e);for(let[e,n]of Object.entries(t))r.setAttribute(e,String(n));return n?.appendChild(r),r}function O(e){return e.trim().split(/\s+/).map(e=>{let[t,n]=e.split(`,`).map(Number);return[t??0,n??0]})}function ue(e){let{x:t,y:n,w:r,h:i}=e;return e.shape===`mux`?`${t},${n} ${t+r},${n+i*.12} ${t+r},${n+i*.88} ${t},${n+i}`:e.shape===`alu`?`${t},${n} ${t+r},${n+i*.2} ${t+r},${n+i*.8} ${t},${n+i} ${t},${n+i*.6} ${t+r*.2},${n+i*.5} ${t},${n+i*.4}`:null}function de(e){let t=[];e.forEach((e,n)=>{let r=O(e.pts);for(let e=1;e<r.length;e++)t.push({a:r[e-1],b:r[e],w:n})});let n=new Map;for(let e of t)n.set(e.a.join(`,`),e.a),n.set(e.b.join(`,`),e.b);let r=[];for(let[e,i]of n.values()){let n=new Set,a=new Set;for(let r of t){let[t,o]=r.a,[s,c]=r.b,l=(s-t)*(i-o)-(c-o)*(e-t);if(Math.abs(l)>.01||e<Math.min(t,s)-.01||e>Math.max(t,s)+.01||i<Math.min(o,c)-.01||i>Math.max(o,c)+.01)continue;let u=(e,t)=>`${Math.sign(e)},${Math.sign(t)}`;(e!==t||i!==o)&&n.add(u(t-e,o-i)),(e!==s||i!==c)&&n.add(u(s-e,c-i)),a.add(r.w)}n.size>=3&&r.push({x:e,y:i,wires:[...a]})}return r}var et=class{svg;wireEls=[];blockEls=[];dotEls=[];selected=null;def;constructor(e,t){this.def=e;let n=D(`svg`,{viewBox:`0 0 ${e.width} ${e.height}`,class:`schem`});this.svg=n,D(`path`,{d:`M0,1 L10,5 L0,9 z`,fill:`context-stroke`},D(`marker`,{id:`arrow`,viewBox:`0 0 10 10`,refX:9,refY:5,markerWidth:7,markerHeight:7,orient:`auto-start-reverse`},D(`defs`,{},n)));let r=D(`g`,{},n);for(let n of e.blocks){let e=D(`g`,{class:`blk k-${n.kind}`,"data-id":n.id},r),i=ue(n);i?D(`polygon`,{points:i,class:`body`},e):D(`rect`,{x:n.x,y:n.y,width:n.w,height:n.h,rx:n.kind===`group`?10:6,class:`body`},e);let a=n.x+n.w/2,o=n.kind===`group`?n.y+16:n.kind===`pin`?n.y+n.h/2+5:n.shape===`alu`?n.y+n.h/2-10:n.y+24,s=n.tpos?D(`text`,{x:n.tpos[0],y:n.tpos[1],class:`btitle small`,"text-anchor":n.tpos[2]},e):D(`text`,{x:n.kind===`group`?n.x+10:a,y:o,class:`btitle`,"text-anchor":n.kind===`group`?`start`:`middle`},e);s.textContent=n.title;let c=o+18;for(let t of n.sub??[]){let n=D(`text`,{x:a,y:c,class:`bsub`,"text-anchor":`middle`},e);n.textContent=t,c+=16}let l=[];if(n.live)for(let t=0;t<4;t++)l.push(D(`text`,{x:a,y:c+4+t*19,class:`blive`,"text-anchor":`middle`},e));for(let t of n.ports??[]){let n=D(`text`,{x:t.x,y:t.y,class:`port`,"text-anchor":t.anchor??`start`},e);n.textContent=t.text}n.kind!==`group`&&e.addEventListener(`click`,()=>{this.selected?.classList.remove(`sel`),e.classList.add(`sel`),this.selected=e,t(n.id)}),this.blockEls.push({b:n,g:e,live:l,wires:[]})}let i=D(`g`,{class:`wires-base`},n),a=D(`g`,{class:`wires-active`},n),o=D(`g`,{class:`labels`},n);for(let t of e.wires){let r=O(t.pts),[s,c]=r[r.length-1],l=e.blocks.some(e=>e.kind!==`group`&&s>=e.x-4&&s<=e.x+e.w+4&&c>=e.y-4&&c<=e.y+e.h+4)?{"marker-end":`url(#arrow)`}:{};D(`polyline`,{points:t.pts,class:`wbase${t.ctl?` ctl`:``}`,...l},i);let u=D(`g`,{class:`wire${t.ctl?` ctl`:``}${t.state?` state`:``}`},a);D(`polyline`,{points:t.pts,class:`wline`,...l},u),D(`polyline`,{points:t.pts,class:`wflow`},u);let d=D(`title`,{},D(`polyline`,{points:t.pts,class:`whit`},n));d.textContent=t.name;let f=null,p=null;if(t.at){let n=t.stub?rt(t.pts,e.width):tt(t.pts,e.width,t.lpos??.5);p=D(`rect`,{class:`wlabel-bg${t.ctl?` ctl`:``}`,rx:4,height:18,y:n.y-13},o),f=D(`text`,{x:n.x,y:n.y,class:`wlabel${t.ctl?` ctl`:``}`,"text-anchor":n.anchor},o)}this.wireEls.push({w:t,g:u,label:f,bg:p,title:d,text:``})}e.wires.forEach((e,t)=>{let n=O(e.pts);for(let[e,r]of[n[0],n[n.length-1]])for(let n of this.blockEls){let i=n.b;i.kind!==`group`&&e>=i.x-4&&e<=i.x+i.w+4&&r>=i.y-4&&r<=i.y+i.h+4&&!n.wires.includes(t)&&n.wires.push(t)}});for(let t of de(e.wires))this.dotEls.push({el:D(`circle`,{cx:t.x,cy:t.y,r:3.5,class:`dot`},a),wires:t.wires});for(let t of e.notes??[]){let e=D(`text`,{x:t.x,y:t.y,class:t.cls??`note`,"text-anchor":t.anchor??`start`},n);e.textContent=t.text}}select(e){this.selected?.classList.remove(`sel`),this.selected=null;let t=this.blockEls.find(t=>t.b.id===e);t&&(t.g.classList.add(`sel`),this.selected=t.g)}update(e,t,n){let r=this.def;this.svg.classList.toggle(`nodim`,!n);let i=[];for(let n of this.wireEls){let r=n.w.on(t,e);i.push(r),n.g.classList.toggle(`on`,r);let a=n.w.val?n.w.val(e):``;if(n.title.textContent=a?`${n.w.name} = ${a}`:n.w.name,n.label&&n.bg){let e=r&&a?n.w.tag?`${n.w.tag} ${a}`:a:``;if(e!==n.text){n.text=e,n.label.textContent=e;let t=0,r=0;try{let e=n.label.getBBox();t=e.x,r=e.width}catch{r=e.length*8.2;let i=Number(n.label.getAttribute(`x`)),a=n.label.getAttribute(`text-anchor`);t=a===`middle`?i-r/2:a===`end`?i-r:i}n.bg.setAttribute(`x`,String(t-5)),n.bg.setAttribute(`width`,String(e?r+10:0))}}}for(let e of this.dotEls)e.el.classList.toggle(`on`,e.wires.some(e=>i[e]));for(let n of this.blockEls){if(n.b.kind===`group`)continue;let a=n.wires.filter(e=>!r.wires[e].state),o=n.wires.length>0?a.some(e=>i[e]):!n.b.on||n.b.on(t,e),s=!o&&n.wires.some(e=>i[e]&&r.wires[e].state);if(n.g.classList.toggle(`off`,!o&&!s),n.g.classList.toggle(`lit`,o),n.g.classList.toggle(`act`,s),n.b.live){let r=n.b.live(e,t);n.live.forEach((e,t)=>{e.textContent=r[t]??``})}}}};function tt(e,t,n){let r=O(e),i=null;for(let e=1;e<r.length;e++){let[t,a]=r[e-1],[o,s]=r[e];a===s&&Math.abs(o-t)>(i?.len??0)&&(i={x:Math.min(t,o)+Math.abs(o-t)*n,y:a,len:Math.abs(o-t)})}if(i&&i.len>=40)return{x:i.x,y:i.y<30?i.y+22:i.y-9,anchor:`middle`};let a=r[0][1],o=r[0][0],s=0;for(let e=1;e<r.length;e++){let[t,n]=r[e-1],[i,c]=r[e];t===i&&Math.abs(c-n)>s&&(s=Math.abs(c-n),o=t,a=(n+c)/2)}let c=o+180<t;return{x:c?o+9:o-9,y:a+5,anchor:c?`start`:`end`}}var nt=62;function rt(e,t){let n=O(e),[r,i]=n[0],[a,o]=n[1]??n[0],s=Math.min(Math.max(r,nt),t-nt);return r===a?o>i?{x:s,y:i-8,anchor:`middle`}:{x:s,y:i+19,anchor:`middle`}:a>r?{x:r-6,y:i+5,anchor:`end`}:{x:r+6,y:i+5,anchor:`start`}}var k=e=>(e>>>0).toString(16).padStart(8,`0`),A=e=>`0x`+k(e),j=(e,t)=>(e>>>0).toString(2).padStart(t,`0`),M=e=>e?`1`:`0`,N=[`ADD`,`SUB`,`AND`,`OR`,`XOR`,`SLT`,`SLTU`,`SLL`,`SRL`,`SRA`],it=[`I`,`S`,`B`,`J`,`U`],P=[`PC + 4`,`PC + imm`,`JALR`],at=function(e,t,n){let r=e=>e+t.reduce((t,[n,r])=>t+(e>n?r:0),0),i=e=>e+n.reduce((t,[n,r])=>t+(e>n?r:0),0),a=e=>e.trim().split(/\s+/).map(e=>{let[t,n]=e.split(`,`).map(Number);return`${r(t??0)},${i(n??0)}`}).join(` `),o=e=>{let t=e.trim().split(/\s+/).map(e=>e.split(`,`).map(Number)),n=t[t.length-1],a=r(n[0]??0),o=i(n[1]??0);return t.map(([e,t])=>`${a+(e??0)-(n[0]??0)},${o+(t??0)-(n[1]??0)}`).join(` `)};return{width:r(e.width),height:i(e.height),blocks:e.blocks.map(e=>({...e,x:r(e.x),y:i(e.y),w:r(e.x+e.w)-r(e.x),h:i(e.y+e.h)-i(e.y),ports:e.ports?.map(e=>({...e,x:r(e.x),y:i(e.y)})),tpos:e.tpos?[r(e.tpos[0]),i(e.tpos[1]),e.tpos[2]]:void 0})),wires:e.wires.map(e=>({...e,pts:e.stub?o(e.pts):a(e.pts),at:e.at?[r(e.at[0]),i(e.at[1])]:void 0})),notes:e.notes?.map(e=>({...e,x:r(e.x),y:i(e.y)}))}}({width:1600,height:800,blocks:[{id:`cu`,kind:`group`,x:500,y:20,w:950,h:165,title:`control unit (combinational)`},{id:`controller`,kind:`ctl`,x:520,y:50,w:220,h:110,title:`controller`,live:(e,t)=>[t.cls]},{id:`aludec`,kind:`ctl`,x:840,y:50,w:240,h:110,title:`alu_decoder`,live:(e,t)=>t.alu?[`alu_op = ${N[e.now.ctl.aluOp]??`?`}`]:[]},{id:`brlogic`,kind:`ctl`,x:1120,y:50,w:290,h:110,title:`branch_logic`,live:(e,t)=>t.rst?[]:[`pc_src = ${P[e.now.pcSrc]??`?`}`,t.branch?e.now.pcSrc===1?`branch taken`:`branch not taken`:``]},{id:`pcmux`,kind:`comb`,shape:`mux`,x:46,y:300,w:46,h:170,title:`PC mux`,tpos:[69,490,`middle`],ports:[{x:50,y:334,text:`00`},{x:50,y:389,text:`01`},{x:50,y:444,text:`10`}]},{id:`pc`,kind:`seq`,x:125,y:355,w:90,h:60,title:`PC`,live:e=>[k(e.pc)]},{id:`imem`,kind:`mem`,x:270,y:300,w:160,h:170,title:`Instruction memory`,live:e=>[k(e.instruction),l(e.instruction,e.pc)]},{id:`add4`,kind:`comb`,x:270,y:540,w:100,h:40,title:`PC + 4`},{id:`addimm`,kind:`comb`,x:270,y:605,w:100,h:40,title:`PC + imm`},{id:`rf`,kind:`seq`,x:540,y:270,w:180,h:220,title:`Register file`,live:(e,t)=>[t.regWrite?`write x${e.now.rd}`:``],ports:[{x:546,y:304,text:`rs1`},{x:546,y:339,text:`rs2`},{x:546,y:414,text:`rd`},{x:546,y:459,text:`wdata`},{x:714,y:319,text:`rdata1`,anchor:`end`},{x:714,y:424,text:`rdata2`,anchor:`end`}]},{id:`imm`,kind:`comb`,x:540,y:525,w:180,h:65,title:`Imm generator`,live:(e,t)=>t.immUsed?[`${it[e.now.ctl.immSrc]??`?`}: ${e.now.imm|0}`]:[]},{id:`amux`,kind:`comb`,shape:`mux`,x:785,y:255,w:40,h:120,title:`A mux`,tpos:[781,266,`end`],ports:[{x:793,y:284,text:`00`},{x:793,y:319,text:`01`},{x:793,y:354,text:`10`}]},{id:`bmux`,kind:`comb`,shape:`mux`,x:785,y:395,w:40,h:90,title:`B mux`,tpos:[781,392,`end`],ports:[{x:795,y:424,text:`0`},{x:795,y:464,text:`1`}]},{id:`alu`,kind:`comb`,shape:`alu`,x:875,y:270,w:105,h:220,title:`ALU`,live:(e,t)=>t.alu?[N[e.now.ctl.aluOp]??`?`]:[]},{id:`store`,kind:`comb`,x:1060,y:405,w:150,h:75,title:`store_unit`},{id:`load`,kind:`comb`,x:1060,y:515,w:150,h:75,title:`load_unit`},{id:`jmask`,kind:`comb`,x:1060,y:625,w:130,h:40,title:`jalr_mask`},{id:`dmem`,kind:`mem`,x:1270,y:280,w:140,h:330,title:`Data memory`,live:(e,t)=>t.mem?[t.load?`read`:`write`,`word ${e.now.dmemAddr>>>2&255}`]:[],ports:[{x:1276,y:384,text:`addr`},{x:1276,y:429,text:`wdata`},{x:1276,y:464,text:`byte_en`},{x:1276,y:499,text:`re`},{x:1276,y:539,text:`rdata`}]},{id:`resmux`,kind:`comb`,shape:`mux`,x:1480,y:300,w:46,h:170,title:`result mux`,tpos:[1503,292,`middle`],ports:[{x:1484,y:334,text:`00`},{x:1484,y:389,text:`01`},{x:1484,y:444,text:`10`}]}],wires:[{name:`pc_mux_out (next PC)`,pts:`92,385 125,385`,on:e=>!e.rst,val:e=>A(e.now.pcMuxOut)},{name:`instruction_addr`,tag:`addr`,lpos:.23,pts:`101,385 101,500 350,500 350,470`,on:e=>!e.rst,val:e=>A(e.now.instructionAddr),at:[118,494]},{name:`pc_current`,pts:`215,385 240,385`,on:e=>e.pcPlus4||e.resPc4||e.pcTarget||e.aPc,val:e=>A(e.pc)},{name:`pc_current`,pts:`240,385 240,550 270,550`,on:e=>e.pcPlus4||e.resPc4,val:e=>A(e.pc)},{name:`pc_current`,pts:`240,385 240,615 270,615`,on:e=>e.pcTarget,val:e=>A(e.pc)},{name:`pc_current (A mux 10)`,tag:`PC`,pts:`240,385 240,218 760,218 760,350 785,350`,on:e=>e.aPc,val:e=>A(e.pc),at:[300,212]},{name:`instruction`,pts:`430,385 460,385`,on:e=>!e.rst,val:e=>A(e.instruction)},{name:`opcode`,tag:`opcode`,pts:`460,385 460,205 650,205 650,160`,on:e=>!e.rst,val:e=>j(e.instruction&127,7),at:[466,255]},{name:`funct3, funct7[5]`,tag:`funct3 f7`,pts:`650,205 950,205 950,160`,on:e=>e.alu,val:e=>`${j(e.instruction>>>12&7,3)} ${e.instruction>>>30&1}`,at:[700,199]},{name:`funct3`,tag:`funct3`,pts:`950,205 1300,205 1300,160`,on:e=>e.branch,val:e=>j(e.instruction>>>12&7,3),at:[1306,199]},{name:`rs1 = instr[19:15]`,tag:`rs1`,pts:`460,385 460,300 540,300`,on:e=>e.rs1,val:e=>`x${e.now.rs1}`,at:[466,294]},{name:`rs2 = instr[24:20]`,tag:`rs2`,pts:`460,385 460,335 540,335`,on:e=>e.rs2,val:e=>`x${e.now.rs2}`,at:[466,329]},{name:`rd = instr[11:7]`,tag:`rd`,pts:`460,385 460,410 540,410`,on:e=>e.regWrite,val:e=>`x${e.now.rd}`,at:[466,404]},{name:`instr[31:7]`,tag:`[31:7]`,pts:`460,385 460,557 540,557`,on:e=>e.immUsed,val:e=>k(e.instruction>>>7).slice(1),at:[466,551]},{name:`rdata1`,tag:`rdata1`,lpos:1/3,pts:`720,315 785,315`,on:e=>e.aRs1,val:e=>k(e.now.rdata1),at:[723,308]},{name:`rdata2`,tag:`rdata2`,pts:`720,420 745,420`,on:e=>e.bRs2||e.store,val:e=>k(e.now.rdata2),at:[723,414]},{name:`rdata2 (B mux 0)`,pts:`745,420 785,420`,on:e=>e.bRs2,val:e=>k(e.now.rdata2)},{name:`rdata2 (store data)`,tag:`store data`,pts:`745,420 745,512 1040,512 1040,425 1060,425`,on:e=>e.store,val:e=>A(e.now.rdata2),at:[880,528]},{name:`constant 0 (A mux 00)`,stub:!0,pts:`745,280 785,280`,on:e=>e.aZero,val:()=>`0`,at:[769,274]},{name:`imm32`,tag:`imm`,pts:`720,557 765,557 765,460 785,460`,on:e=>e.bImm,val:e=>k(e.now.imm),at:[723,551]},{name:`imm32 (to PC + imm)`,tag:`imm`,pts:`720,557 765,557 765,595 255,595 255,635 270,635`,on:e=>e.pcTarget,val:e=>k(e.now.imm),at:[723,551]},{name:`src_a_mux_out`,pts:`825,315 875,315`,on:e=>e.alu,val:e=>A(e.now.srcA)},{name:`src_b_mux_out`,pts:`825,440 875,440`,on:e=>e.alu,val:e=>A(e.now.srcB)},{name:`zero`,tag:`zero`,pts:`927,292 927,220 1200,220 1200,160`,on:e=>e.branch,val:e=>M(e.now.zero),at:[933,250]},{name:`alu_res`,pts:`980,380 1010,380`,on:e=>e.mem||e.resAlu||e.pcJalr,val:e=>A(e.now.aluRes)},{name:`alu_res (dmem_addr)`,tag:`addr`,lpos:.82,pts:`1010,380 1270,380`,on:e=>e.mem,val:e=>A(e.now.aluRes),at:[1080,374]},{name:`alu_res (result mux 00)`,tag:`alu_res`,pts:`1010,380 1010,250 1450,250 1450,330 1480,330`,on:e=>e.resAlu,val:e=>A(e.now.aluRes),at:[1100,244]},{name:`alu_res[1:0] (store lanes)`,tag:`[1:0]`,pts:`1010,380 1010,460 1060,460`,on:e=>e.store,val:e=>j(e.now.aluRes&3,2),at:[1015,454]},{name:`alu_res[1:0] (load select)`,tag:`[1:0]`,pts:`1010,380 1010,535 1060,535`,on:e=>e.load,val:e=>j(e.now.aluRes&3,2),at:[1015,529]},{name:`alu_res (JALR target)`,tag:`alu_res`,pts:`1010,380 1010,645 1060,645`,on:e=>e.pcJalr,val:e=>A(e.now.aluRes),at:[1004,641],anchor:`end`},{name:`dmem_wdata`,tag:`wdata`,pts:`1210,425 1270,425`,on:e=>e.store,val:e=>k(e.now.dmemWdata),at:[1212,419]},{name:`dmem_byte_en`,tag:`byte_en`,pts:`1210,460 1270,460`,on:e=>e.store,val:e=>j(e.now.dmemByteEn,4),at:[1218,454]},{name:`dmem_read (re)`,stub:!0,tag:`re`,pts:`1222,500 1270,500`,ctl:!0,on:e=>e.load,val:e=>M(e.now.dmemRead),at:[1222,494]},{name:`dmem_rdata`,tag:`rdata`,pts:`1270,535 1210,535`,on:e=>e.load,val:e=>k(e.now.dmemRdata),at:[1212,529]},{name:`load_data`,tag:`load_data`,pts:`1210,570 1240,570 1240,625 1440,625 1440,385 1480,385`,on:e=>e.resLoad,val:e=>A(e.now.loadData),at:[1250,619]},{name:`result (write-back)`,tag:`result`,pts:`1526,385 1560,385 1560,700 445,700 445,455 540,455`,on:e=>e.regWrite,val:e=>A(e.now.result),at:[1e3,694]},{name:`pc_plus4 (result mux 10)`,tag:`PC+4`,pts:`370,560 400,560 400,680 1460,680 1460,440 1480,440`,on:e=>e.resPc4,val:e=>A(e.now.pcPlus4),at:[800,674]},{name:`pc_plus4 (PC mux 00)`,tag:`PC+4`,pts:`370,560 400,560 400,740 12,740 12,330 46,330`,on:e=>e.pcPlus4,val:e=>A(e.now.pcPlus4),at:[200,734]},{name:`pc_plusimm (PC mux 01)`,tag:`PC+imm`,pts:`370,625 385,625 385,765 22,765 22,385 46,385`,on:e=>e.pcTarget,val:e=>A(e.now.pcPlusImm),at:[200,759]},{name:`jalr_out (PC mux 10)`,tag:`jalr_out`,pts:`1190,645 1220,645 1220,790 32,790 32,440 46,440`,on:e=>e.pcJalr,val:e=>A(e.now.jalrOut),at:[700,784]},{name:`pc_src`,tag:`pc_src`,lpos:.2,pts:`1265,50 1265,14 69,14 69,310`,ctl:!0,on:e=>!e.rst,val:e=>j(e.now.pcSrc,2),at:[300,11]},{name:`alu_kind`,tag:`alu_kind`,pts:`740,90 840,90`,ctl:!0,on:e=>e.alu,val:e=>j(e.now.ctl.aluKind,2),at:[746,84]},{name:`branch, jal, jalr`,pts:`740,135 755,135 755,175 1105,175 1105,135 1120,135`,ctl:!0,on:e=>!e.rst,lpos:.15,tag:`branch jal jalr`,val:e=>`${M(e.now.ctl.branch)} ${M(e.now.ctl.jal)} ${M(e.now.ctl.jalr)}`,at:[770,171]},{name:`reg_write & ~rst`,stub:!0,tag:`reg_write`,pts:`630,232 630,270`,ctl:!0,on:e=>e.regWrite,val:e=>M(e.now.regWriteEn),at:[636,248]},{name:`imm_src`,stub:!0,tag:`imm_src`,pts:`630,630 630,590`,ctl:!0,on:e=>e.immUsed,val:e=>j(e.now.ctl.immSrc,3),at:[636,630]},{name:`a_sel`,stub:!0,tag:`a_sel`,pts:`805,226 805,262`,ctl:!0,on:e=>e.alu,val:e=>j(e.now.ctl.aSel,2),at:[811,244]},{name:`alu_src`,stub:!0,tag:`alu_src`,pts:`805,520 805,480`,ctl:!0,on:e=>e.alu,val:e=>String(e.now.ctl.aluSrc),at:[811,500]},{name:`alu_op`,tag:`alu_op`,pts:`1000,160 1000,232 960,232 960,305.6`,ctl:!0,on:e=>e.alu,val:e=>j(e.now.ctl.aluOp,4),at:[966,250]},{name:`mem_write`,stub:!0,tag:`mem_write`,pts:`1100,360 1100,405`,ctl:!0,on:e=>e.store,val:e=>M(e.now.ctl.memWrite),at:[1094,356],anchor:`end`},{name:`funct3 (store)`,stub:!0,tag:`funct3`,pts:`1170,360 1170,405`,ctl:!0,on:e=>e.store,val:e=>j(e.now.ctl.funct3,3),at:[1176,356]},{name:`funct3 (load)`,stub:!0,tag:`funct3`,pts:`1200,622 1200,590`,ctl:!0,on:e=>e.load,val:e=>j(e.now.ctl.funct3,3),at:[1194,612],anchor:`end`},{name:`result_src`,stub:!0,tag:`result_src`,pts:`1503,500 1503,460`,ctl:!0,on:e=>e.regWrite,val:e=>j(e.now.ctl.resultSrc,2),at:[1497,505],anchor:`end`}]},[[0,15],[35,25],[100,50],[170,25],[250,50],[262,25],[350,60],[438,35],[445,55],[490,55],[528,20],[630,35],[740,135],[770,40],[850,80],[995,60],[1025,50],[1050,25],[1100,60],[1112,25],[1215,65],[1340,25],[1420,65],[1470,25]],[[0,25],[165,30],[195,45],[240,55],[495,45],[518,30],[600,30],[670,35],[720,35]]);function ot(e,t){let n=t.now,r=n.ctl;switch(e){case`pc`:return{title:`PC (program_counter)`,rows:[[`pc_current`,A(t.pc)],[`next value (pc_mux_out)`,A(n.pcMuxOut)],[`rst`,M(t.rst)]]};case`pcmux`:return{title:`PC mux (mux3)`,rows:[[`00 pc_plus4`,A(n.pcPlus4)],[`01 pc_plusimm`,A(n.pcPlusImm)],[`10 jalr_out`,A(n.jalrOut)],[`pc_src`,`${j(n.pcSrc,2)}  ${P[n.pcSrc]??``}`],[`pc_mux_out`,A(n.pcMuxOut)]]};case`imem`:return{title:`Instruction memory`,rows:[[`address (word)`,`${A(t.pc)}  [${t.pc>>>2&1023}]`],[`instruction`,A(t.instruction)],[`disassembly`,l(t.instruction,t.pc)],[`next fetch (instruction_addr)`,A(n.instructionAddr)]]};case`add4`:return{title:`PC + 4 adder`,rows:[[`pc_current`,A(t.pc)],[`pc_plus4`,A(n.pcPlus4)]]};case`addimm`:return{title:`PC + imm adder`,rows:[[`pc_current`,A(t.pc)],[`imm32`,A(n.imm)],[`pc_plusimm`,A(n.pcPlusImm)]]};case`rf`:return{title:`Register file`,rows:[[`rs1 -> rdata1`,`x${n.rs1} -> ${A(n.rdata1)}`],[`rs2 -> rdata2`,`x${n.rs2} -> ${A(n.rdata2)}`],[`rd`,`x${n.rd}`],[`wdata (result)`,A(n.result)],[`write enable`,M(n.regWriteEn&&n.rd!==0)+(n.regWriteEn&&n.rd===0?` (x0 ignored)`:``)]]};case`imm`:return{title:`Immediate generator`,rows:[[`instruction`,A(t.instruction)],[`imm_src`,`${j(r.immSrc,3)}  ${it[r.immSrc]??``}-type`],[`imm32`,`${A(n.imm)}  (${n.imm|0})`]]};case`amux`:return{title:`A mux (mux3)`,rows:[[`00 constant`,`0`],[`01 rdata1`,A(n.rdata1)],[`10 pc_current`,A(t.pc)],[`a_sel`,j(r.aSel,2)],[`src_a_mux_out`,A(n.srcA)]]};case`bmux`:return{title:`B mux (mux2)`,rows:[[`0 rdata2`,A(n.rdata2)],[`1 imm32`,A(n.imm)],[`alu_src`,String(r.aluSrc)],[`src_b_mux_out`,A(n.srcB)]]};case`alu`:return{title:`ALU`,rows:[[`A`,`${A(n.srcA)}  (${n.srcA|0})`],[`B`,`${A(n.srcB)}  (${n.srcB|0})`],[`alu_op`,`${j(r.aluOp,4)}  ${N[r.aluOp]??``}`],[`alu_res`,`${A(n.aluRes)}  (${n.aluRes|0})`],[`zero`,M(n.zero)]]};case`store`:return{title:`store_unit`,rows:[[`store data (rdata2)`,A(n.rdata2)],[`addr[1:0]`,j(n.aluRes&3,2)],[`funct3`,j(r.funct3,3)],[`mem_write`,M(r.memWrite)],[`wdata`,A(n.dmemWdata)],[`byte_en`,j(n.dmemByteEn,4)]]};case`load`:return{title:`load_unit`,rows:[[`rdata`,A(n.dmemRdata)],[`addr[1:0]`,j(n.aluRes&3,2)],[`funct3`,j(r.funct3,3)],[`load_data`,`${A(n.loadData)}  (${n.loadData|0})`]]};case`jmask`:return{title:`jalr_mask`,rows:[[`alu_res`,A(n.aluRes)],[`jalr_out (bit 0 cleared)`,A(n.jalrOut)]]};case`dmem`:return{title:`Data memory`,rows:[[`dmem_addr`,A(n.dmemAddr)],[`word`,String(n.dmemAddr>>>2&255)],[`dmem_wdata`,A(n.dmemWdata)],[`dmem_byte_en`,j(n.dmemByteEn,4)],[`dmem_read`,M(n.dmemRead)],[`dmem_rdata`,A(n.dmemRdata)]]};case`resmux`:return{title:`Result mux (mux3)`,rows:[[`00 alu_res`,A(n.aluRes)],[`01 load_data`,A(n.loadData)],[`10 pc_plus4`,A(n.pcPlus4)],[`result_src`,j(r.resultSrc,2)],[`result`,A(n.result)]]};case`controller`:return{title:`controller (main decoder)`,rows:[[`opcode`,j(t.instruction&127,7)],[`reg_write`,M(r.regWrite)],[`imm_src`,j(r.immSrc,3)],[`alu_src`,String(r.aluSrc)],[`a_sel`,j(r.aSel,2)],[`alu_kind`,j(r.aluKind,2)],[`mem_write`,M(r.memWrite)],[`mem_read`,M(r.memRead)],[`result_src`,j(r.resultSrc,2)],[`branch / jal / jalr`,`${M(r.branch)} / ${M(r.jal)} / ${M(r.jalr)}`]]};case`aludec`:return{title:`alu_decoder`,rows:[[`alu_kind`,j(r.aluKind,2)],[`funct3`,j(r.funct3,3)],[`funct7[5] (instr[30])`,String(t.instruction>>>30&1)],[`opcode[5]`,String(t.instruction>>>5&1)],[`alu_op`,`${j(r.aluOp,4)}  ${N[r.aluOp]??``}`]]};case`brlogic`:return{title:`branch_logic`,rows:[[`branch / jal / jalr`,`${M(r.branch)} / ${M(r.jal)} / ${M(r.jalr)}`],[`zero`,M(n.zero)],[`funct3`,j(r.funct3,3)],[`pc_src`,`${j(n.pcSrc,2)}  ${P[n.pcSrc]??``}`]]};default:return null}}function st(e){switch(e){case i.R:return`R-type`;case i.I_ALU:return`I-type ALU`;case i.LOAD:return`load`;case i.STORE:return`store`;case i.BRANCH:return`branch`;case i.JAL:return`JAL`;case i.JALR:return`JALR`;case i.LUI:return`LUI`;case i.AUIPC:return`AUIPC`;case 15:return`FENCE (no-op)`;case 115:return`SYSTEM (no-op)`;default:return`invalid (no-op)`}}function ct(e){let t=e.now,n=e.instruction&127,r=e.rst,a=e=>!r&&n===e,s=t.regWriteEn&&t.rd!==0,c=a(i.R)&&s,l=a(i.I_ALU)&&s,u=a(i.LUI)&&s,d=a(i.AUIPC)&&s,f=a(i.LOAD),p=a(i.STORE),m=a(i.BRANCH),h=a(i.JAL),g=a(i.JALR),_=t.dmemRead,v=t.dmemByteEn!==0,y=_||v,b=s,x=!r&&t.pcSrc===o.TARGET,S=l||f||p||g||u||d;return{rst:r,cls:r?`reset`:st(n),rs1:c||l||f||p||m||g,rs2:c||p||m,imm:l||f||p||m||h||g||u||d,immUsed:S||x,alu:c||l||f||p||m||g||u||d,aRs1:c||l||f||p||m||g,aPc:d,aZero:u,bRs2:c||m,bImm:S,load:_,store:v,mem:y,regWrite:b,resAlu:b&&(c||l||u||d),resLoad:b&&f,resPc4:b&&(h||g),branch:m,jal:h,jalr:g,pcPlus4:!r&&t.pcSrc===o.PLUS4,pcTarget:x,pcJalr:!r&&t.pcSrc===o.JALR}}var lt=class{view;details;selected=null;last=null;dim=!0;constructor(e,t){this.details=t,this.view=new et(at,e=>{this.selected=e,this.drawDetails()});let n=document.createElement(`div`);n.className=`diagram`,n.appendChild(this.view.svg),e.appendChild(n),t.addEventListener(`click`,e=>{e.target.closest(`.close`)&&(this.selected=null,this.view.select(null),this.drawDetails())}),this.drawDetails()}update(e){this.last=e,this.view.update(e,ct(e),this.dim),this.drawDetails()}drawDetails(){let e=this.selected&&this.last?ot(this.selected,this.last):null;if(this.details.hidden=!e,!e)return;let t=e.rows.map(([e,t])=>`<tr><td>${e}</td><td>${t}</td></tr>`).join(``);this.details.innerHTML=`<div class="dhead"><h2>${e.title}</h2><button class="close" title="Close">x</button></div><table>${t}</table>`}},F=e=>`<code>${e}</code>`,ut=[{id:`start`,title:`Quick start`,html:`
<ol>
<li>Pick a program in the <b>Program</b> panel (bottom left), e.g. <i>Loop: add 1 to 10</i>. Loading a program clears all state.</li>
<li>Press <b>Step</b> to execute one clock. In this single-cycle core one clock = one instruction.</li>
<li>Watch the diagram: the blue path is what the current instruction uses; values are written on the wires.</li>
<li>Press <b>Run</b> to keep going at the <b>Speed</b> you set, or <b>Fast-forward</b> to run as fast as possible.</li>
<li>Results appear in the <b>Register file</b> and the <b>Data memory</b>.</li>
</ol>
<p>Press <kbd>Esc</kbd> to close this panel. Use the search box to jump to a block, signal or panel.</p>`},{id:`controls`,title:`Run controls and status`,html:`
<p>The controls sit directly under the diagram.</p>
<table>
<tr><td><b>Reset</b></td><td>One clock with ${F(`rst`)} = 1: the PC goes back to 0. The registers and the data memory keep their values, because they have no reset.</td></tr>
<tr><td><b>Step</b></td><td>One clock (= one instruction). Disabled while running.</td></tr>
<tr><td><b>Run / Pause</b></td><td>Runs at the speed of the slider; the same button pauses.</td></tr>
<tr><td><b>Fast-forward</b></td><td>Runs as fast as the simulator can, redrawing about 10 times a second.</td></tr>
<tr><td><b>Speed</b></td><td>1, 10, 100, 1k, 10k, 100k clocks per second, or <b>max</b>. Can be changed while running.</td></tr>
<tr><td><b>Stop on: end of program</b></td><td>Run / Fast-forward stops when an instruction jumps to itself, e.g. ${F(`end: j end`)}.</td></tr>
<tr><td><b>Breakpoints</b></td><td>Click a line in the <b>Listing</b>. Execution stops <i>before</i> that instruction. Run from a breakpoint continues past it. The count is shown next to the stop options.</td></tr>
</table>
<p><b>Header chips:</b> <b>cycle</b> = clocks since the program was loaded; <b>speed</b> = measured clocks per second; the last chip shows paused, running, fast-forward or reset.</p>`},{id:`diagrams`,title:`Reading the diagrams`,html:`
<table>
<tr><td><b>Blue wires</b></td><td>Data the current instruction uses, with dashes flowing from source to destination.</td></tr>
<tr><td><b>Red wires</b></td><td>Control signals (${F(`reg_write`)}, ${F(`alu_op`)}, ${F(`pc_src`)}, ...). Short red arrows are outputs of the control unit, labelled with name and value.</td></tr>
<tr><td><b>Grey / faded</b></td><td>Not used this cycle. Untick <b>Dim unused parts</b> to see everything at full strength.</td></tr>
<tr><td><b>Labels on wires</b></td><td>Current values, e.g. ${F(`addr 0x00000004`)}, ${F(`byte_en 1111`)}, ${F(`rdata ...`)}.</td></tr>
<tr><td><b>Hover a wire</b></td><td>Shows its RTL signal name and value.</td></tr>
<tr><td><b>Click a block</b></td><td>Opens a details box (bottom right) with its inputs, outputs and state. Close it with its <b>x</b>.</td></tr>
<tr><td><b>Text in blocks</b></td><td>Live values: PC, the instruction and its disassembly, ALU operation, instruction class.</td></tr>
</table>
<p>A block is lit only through lit wires, so a lit block always has a lit input or output. Values shown are those of the <b>current</b> cycle, before the next rising edge.</p>`},{id:`core`,title:`Core and datapath`,html:`
<p>Single-cycle RV32I, the first version of this processor: every instruction completes in one clock.</p>
<table>
<tr><td><b>PC, PC mux</b></td><td>${F(`PC`)} holds ${F(`pc_current`)}. The PC mux picks the next PC: ${F(`00`)} PC + 4, ${F(`01`)} PC + imm (taken branch, JAL), ${F(`10`)} JALR target. Its select is ${F(`pc_src`)} from ${F(`branch_logic`)}.</td></tr>
<tr><td><b>Instruction memory</b></td><td>1K x 32, synchronous read. Fetch happens on the rising edge with the <i>next</i> PC as address (${F(`instruction_addr`)} = pc_mux_out, 0 in reset), so the instruction for the new PC is ready when the PC changes.</td></tr>
<tr><td><b>Control unit</b></td><td>${F(`controller`)} decodes the opcode into the control signals; ${F(`alu_decoder`)} turns alu_kind, funct3 and funct7[5] into ${F(`alu_op`)}; ${F(`branch_logic`)} uses ${F(`zero`)}, funct3 and branch/jal/jalr to choose ${F(`pc_src`)}.</td></tr>
<tr><td><b>Register file</b></td><td>32 x 32. Reads ${F(`rs1`)} / ${F(`rs2`)} asynchronously (${F(`rdata1`)}, ${F(`rdata2`)}); writes ${F(`rd`)} with ${F(`result`)} on the rising edge when ${F(`reg_write`)} is 1. x0 always reads 0.</td></tr>
<tr><td><b>Imm generator</b></td><td>Builds the I, S, B, J or U immediate (${F(`imm_src`)}), sign-extended to 32 bits.</td></tr>
<tr><td><b>A mux</b></td><td>${F(`00`)} constant 0 (LUI), ${F(`01`)} rdata1, ${F(`10`)} PC (AUIPC); select ${F(`a_sel`)}.</td></tr>
<tr><td><b>B mux</b></td><td>${F(`0`)} rdata2, ${F(`1`)} imm; select ${F(`alu_src`)}.</td></tr>
<tr><td><b>ALU</b></td><td>ADD SUB AND OR XOR SLT SLTU SLL SRL SRA. ${F(`zero`)} goes to branch_logic (branches compare with SUB, SLT or SLTU).</td></tr>
<tr><td><b>store_unit</b></td><td>Moves rdata2 into the right byte lanes (${F(`wdata`)}) and sets ${F(`byte_en`)} from funct3 (SB/SH/SW) and address bits [1:0].</td></tr>
<tr><td><b>load_unit</b></td><td>Picks the byte or halfword from ${F(`rdata`)} using address bits [1:0] and sign- or zero-extends it (LB, LH, LW, LBU, LHU).</td></tr>
<tr><td><b>jalr_mask</b></td><td>ALU result with bit 0 cleared: the JALR target.</td></tr>
<tr><td><b>Result mux</b></td><td>${F(`00`)} ALU, ${F(`01`)} load data, ${F(`10`)} PC + 4 (JAL, JALR); select ${F(`result_src`)}.</td></tr>
</table>
<p><b>Path per instruction</b> (what lights up):</p>
<table>
<tr><td>R-type / I-type</td><td>rs1 (+ rs2 or imm) -> ALU -> result mux 00 -> rd</td></tr>
<tr><td>Load</td><td>rs1 + imm -> ALU = address -> data memory (re) -> load_unit -> result mux 01 -> rd</td></tr>
<tr><td>Store</td><td>rs1 + imm -> address; rdata2 -> store_unit -> wdata + byte_en -> data memory</td></tr>
<tr><td>Branch</td><td>ALU compares rs1, rs2 -> zero -> branch_logic -> PC + imm if taken, else PC + 4</td></tr>
<tr><td>JAL</td><td>PC + imm -> PC; PC + 4 -> rd</td></tr>
<tr><td>JALR</td><td>(rs1 + imm) &amp; ~1 -> PC; PC + 4 -> rd</td></tr>
<tr><td>LUI / AUIPC</td><td>0 + imm / PC + imm -> rd</td></tr>
</table>
<p>FENCE, ECALL and EBREAK execute as <b>no-ops</b> (no traps in this core). An instruction that writes x0 (e.g. ${F(`nop`)}) uses no datapath beyond fetch and PC + 4. While ${F(`rst`)} is 1, all writes are gated off.</p>
<p><b>Data memory:</b> 256 words = 1 KB, connected directly to the core. It looks only at address bits [9:2], so it repeats every 1 KB. It is read in the same cycle.</p>`},{id:`versions`,title:`This version and the current one`,html:`
<table>
<tr><td></td><td><b>Single-cycle (here)</b></td><td><b>Current: 5-stage pipeline</b></td></tr>
<tr><td>Instructions at the same time</td><td>1</td><td>up to 5</td></tr>
<tr><td>Clocks per instruction</td><td>always 1</td><td>1, plus stalls and flushes</td></tr>
<tr><td>Forwarding, stalls, flushes</td><td>not needed</td><td>yes</td></tr>
<tr><td>Multiply and divide</td><td>no</td><td>yes</td></tr>
<tr><td>Data memory</td><td>read in the same cycle</td><td>answers one cycle later</td></tr>
</table>
<p>Why the change: in one long cycle a load must pass the register file, the ALU, the data memory and the result mux before the next clock edge. That limits the clock. The pipeline cuts this path into pieces. The current processor is described in the <a href="../GUIDE.html">guide</a>.</p>`},{id:`program`,title:`Program panel and assembler`,html:`
<table>
<tr><td><b>Program list</b></td><td>Three small examples, three test programs (program1 to 3) and <b>Custom Program</b> (your own code).</td></tr>
<tr><td><b>Code</b></td><td>Assembly editor. <b>Assemble and load</b> (or <kbd>Ctrl</kbd>+<kbd>Enter</kbd>) assembles and loads it; errors are listed with line numbers and nothing is loaded. Editing a built-in program switches the list to <i>Custom Program</i>.</td></tr>
<tr><td><b>Listing</b></td><td>Address, your source line and the disassembly of each word. The current PC is highlighted; click a line for a breakpoint (red mark).</td></tr>
</table>
<p><b>Assembler</b> (GNU syntax): all RV32I instructions; registers ${F(`x0`)}-${F(`x31`)} or ABI names (${F(`zero ra sp gp tp t0-t6 s0-s11 fp a0-a7`)}); labels; ${F(`.equ`)} / ${F(`.set`)}; ${F(`.word`)}; numbers like ${F(`42 -5 0x1F 0b101 'A' '\\n'`)}; ${F(`%hi()`)} / ${F(`%lo()`)}; comments with ${F(`#`)} or ${F(`//`)}.</p>
<p>Pseudo-instructions: ${F(`nop li la mv not neg seqz snez sltz sgtz beqz bnez blez bgez bltz bgtz bgt ble bgtu bleu j jal label jr jalr rs ret call tail`)}. ${F(`li`)} becomes one ${F(`addi`)} for 12-bit values, else ${F(`lui`)} + ${F(`addi`)}.</p>
<p>Code goes to instruction memory from address 0 (max 1024 words). ${F(`.data`)} is not supported: data memory cannot be preloaded, so build tables with stores at run time. The CPU never stops by itself: end a program with ${F(`end: j end`)}.</p>`},{id:`regs`,title:`Register file and data memory panels`,html:`
<table>
<tr><td><b>Register file</b></td><td>x0-x31 with ABI names and hex values. <b>Yellow</b>: changed since the last screen update. <b>Blue outline</b>: the register the current instruction writes. Hover a register for its signed and unsigned value.</td></tr>
<tr><td><b>Data memory</b></td><td>All 256 words: rows of 8, row address on the left, byte offset on top. Zero words are faded, <b>yellow</b> = changed since the last update, <b>blue outline</b> = read or written this cycle. Hover a cell for its address.</td></tr>
</table>`},{id:`debug`,title:`Debugging and common workflows`,html:`
<p><b>Step through a program</b></p>
<ol><li>Load it, click <b>Step</b> and watch the diagram: the instruction is in the Instruction memory block, the next PC on the PC mux.</li>
<li>Click a block (ALU, load_unit, Register file) to see every input and output of that cycle.</li></ol>
<p><b>Check a load or store (lw / sw)</b></p>
<ol><li>Set a breakpoint on the line in the Listing, Run, then Step once.</li>
<li>Before the step: the address is on ${F(`alu_res`)} / ${F(`addr`)}, the store data on ${F(`wdata`)} with ${F(`byte_en`)}, or the loaded word on ${F(`rdata`)}.</li>
<li>After the step: check the Data memory panel (store) or the destination register (load).</li></ol>
<p><b>Follow a branch or loop</b>: look at ${F(`zero`)}, ${F(`branch_logic`)} (taken / not taken) and ${F(`pc_src`)}. Put a breakpoint inside the loop and Run to stop once per pass.</p>
<p><b>Unexpected values</b></p>
<ul>
<li>A store to an address above 0x3FF lands in the same 256 words: the memory repeats.</li>
<li>This version has no multiply and divide (RV32M). The assembler does not know them, and their machine codes run as another instruction, e.g. ${F(`mul`)} as ${F(`add`)}.</li>
<li>Program runs on after its end: add ${F(`end: j end`)}; otherwise the fetch wraps to word 0 after 1024 words.</li>
</ul>`}],dt=Object.assign({"./programs/bytes.S":`# Bytes in a word: sb writes one lane, lb and lbu read it back differently.
    .text
    li    t0, 0x11223344
    sw    t0, 0(zero)
    li    t1, 0x80
    sb    t1, 1(zero)         # only byte 1 changes: 0x11228044
    lw    a0, 0(zero)
    lb    a1, 1(zero)         # sign-extended:  0xFFFFFF80
    lbu   a2, 1(zero)         # zero-extended:  0x00000080
end:
    j     end
`,"./programs/fibonacci.S":`# The first 12 Fibonacci numbers, stored in the data memory from address 0.
    .text
    li    t0, 0               # current number
    li    t1, 1               # next number
    li    t2, 0               # address
    li    t3, 48              # end address: 12 words
loop:
    sw    t0, 0(t2)
    add   t4, t0, t1
    mv    t0, t1
    mv    t1, t4
    addi  t2, t2, 4
    blt   t2, t3, loop
end:
    j     end
`,"./programs/program1.hex":`00500093  // addi x1, x0, 5
00700113  // addi x2, x0, 7
002081B3  // add  x3, x1, x2
FFF00213  // addi x4, x0, -1
004182B3  // add  x5, x3, x4
00100013  // addi x0, x0, 1
00000333  // add  x6, x0, x0`,"./programs/program2.hex":`00700093  // addi  x1, x0, 7
FFD00113  // addi  x2, x0, -3
402081B3  // sub   x3, x1, x2
0020F233  // and   x4, x1, x2
0020E2B3  // or    x5, x1, x2
0020C333  // xor   x6, x1, x2
001123B3  // slt   x7, x2, x1
00113433  // sltu  x8, x2, x1
001094B3  // sll   x9, x1, x1
00115533  // srl   x10, x2, x1
401155B3  // sra   x11, x2, x1
0030F613  // andi  x12, x1, 3
0080E693  // ori   x13, x1, 8
FFF0C713  // xori  x14, x1, -1
00012793  // slti  x15, x2, 0
0080B813  // sltiu x16, x1, 8
00409893  // slli  x17, x1, 4
01C15913  // srli  x18, x2, 28
40115993  // srai  x19, x2, 1
FFF00A13  // addi  x20, x0, -1
04000A93  // addi  x21, x0, 64
002AA023  // sw    x2, 0(x21)
000AAB03  // lw    x22, 0(x21)
001A8223  // sb    x1, 4(x21)
004A8B83  // lb    x23, 4(x21)
002A9423  // sh    x2, 8(x21)
008A9C03  // lh    x24, 8(x21)
008ADC83  // lhu   x25, 8(x21)
000A8D03  // lb    x26, 0(x21)
000ACD83  // lbu   x27, 0(x21)
001A81A3  // sb    x1, 3(x21)
000AAE03  // lw    x28, 0(x21)`,"./programs/program3.hex":`00000513  // 000: addi  x10, x0, 0      # count of wrongly executed instructions
00000593  // 004: addi  x11, x0, 0      # count of not-taken fall-throughs
00500093  // 008: addi  x1, x0, 5
00000113  // 00C: addi  x2, x0, 0
00110133  // 010: add   x2, x2, x1      # loop: sum += x1
FFF08093  // 014: addi  x1, x1, -1
FE009CE3  // 018: bne   x1, x0, loop    # taken 4 times
FFF00193  // 01C: addi  x3, x0, -1
00100213  // 020: addi  x4, x0, 1
00008463  // 024: beq   x1, x0, +8      # taken
00150513  // 028: addi  x10, x10, 1     # must be skipped
0041C463  // 02C: blt   x3, x4, +8      # taken
00150513  // 030: addi  x10, x10, 1     # must be skipped
00326463  // 034: bltu  x4, x3, +8      # taken
00150513  // 038: addi  x10, x10, 1     # must be skipped
00325463  // 03C: bge   x4, x3, +8      # taken
00150513  // 040: addi  x10, x10, 1     # must be skipped
0041F463  // 044: bgeu  x3, x4, +8      # taken
00150513  // 048: addi  x10, x10, 1     # must be skipped
00419463  // 04C: bne   x3, x4, +8      # taken
00150513  // 050: addi  x10, x10, 1     # must be skipped
00418463  // 054: beq   x3, x4, +8      # not taken
00158593  // 058: addi  x11, x11, 1     # must run
00009463  // 05C: bne   x1, x0, +8      # not taken
00158593  // 060: addi  x11, x11, 1     # must run
00324463  // 064: blt   x4, x3, +8      # not taken
00158593  // 068: addi  x11, x11, 1     # must run
0041D463  // 06C: bge   x3, x4, +8      # not taken
00158593  // 070: addi  x11, x11, 1     # must run
0041E463  // 074: bltu  x3, x4, +8      # not taken
00158593  // 078: addi  x11, x11, 1     # must run
00327463  // 07C: bgeu  x4, x3, +8      # not taken
00158593  // 080: addi  x11, x11, 1     # must run
00C002EF  // 084: jal   x5, func        # call
02A00393  // 088: addi  x7, x0, 42      # runs after return
00C0006F  // 08C: jal   x0, after       # jump over func
07B00313  // 090: addi  x6, x0, 123     # func
00028067  // 094: jalr  x0, 0(x5)       # return
12345437  // 098: lui   x8, 0x12345
00001497  // 09C: auipc x9, 1
0AD00693  // 0A0: addi  x13, x0, 0xAD   # odd address
00068667  // 0A4: jalr  x12, 0(x13)     # target 0xAD & ~1 = 0xAC
00150513  // 0A8: addi  x10, x10, 1     # must be skipped
00700713  // 0AC: addi  x14, x0, 7      # JALR lands here
0000006F  // 0B0: jal   x0, end         # stop: jump to itself`,"./programs/sum.S":`# Add the numbers 1 to 10. The result is in a0: 55 = 0x37.
    .text
    li    a0, 0               # sum
    li    t0, 1               # next number
    li    t1, 10              # last number
loop:
    add   a0, a0, t0
    addi  t0, t0, 1
    ble   t0, t1, loop
    sw    a0, 0(zero)         # store the sum at address 0
end:
    j     end
`}),I=e=>dt[`./programs/`+e]??``,L=t=>`# ${t}: made from ${t}.hex
    .text
${ce(e(I(t+`.hex`)),l).trimEnd()}
${t===`program3`?``:`end:
    j     end
`}`,en=[{name:`sum`,label:`Loop: add 1 to 10`,source:I(`sum.S`)},{name:`fibonacci`,label:`Fibonacci numbers into the data memory`,source:I(`fibonacci.S`)},{name:`bytes`,label:`Bytes in a word: sb, lb, lbu`,source:I(`bytes.S`)},{name:`program1`,label:`Basic: ADD, ADDI, x0 stays 0 (program1)`,source:L(`program1`)},{name:`program2`,label:`ALU and memory test (program2)`,source:L(`program2`)},{name:`program3`,label:`Loop, branches, JAL, JALR (program3)`,source:L(`program3`)}],R=e=>(e>>>0).toString(16).padStart(8,`0`),z=e=>e.replace(/&/g,`&amp;`).replace(/</g,`&lt;`),tn=`zero.ra.sp.gp.tp.t0.t1.t2.s0.s1.a0.a1.a2.a3.a4.a5.a6.a7.s2.s3.s4.s5.s6.s7.s8.s9.s10.s11.t3.t4.t5.t6`.split(`.`),nn=[1,10,100,1e3,1e4,1e5,1/0];function B(e){let t=document.getElementById(e);if(!t)throw Error(`missing #${e}`);return t}function rn(e){return Number.isFinite(e)?e>=1e6?(e/1e6).toFixed(2)+`M`:e>=1e3?(e/1e3).toFixed(e>=1e4?0:1)+`k`:Math.round(e).toString():`max`}B(`app`).innerHTML=`
<header>
  <h1>Single-Cycle RISC-V 32 <span>Simulator</span></h1>
  <div class="chips">
    <span class="chip">cycle <b id="cycle">0</b></span>
    <span class="chip" id="rateChip">speed <b id="rate">-</b></span>
    <span class="chip state" id="mode">paused</span>
    <a class="btn help-btn" href="../GUIDE.html">Guide</a>
    <button id="themeBtn" class="btn help-btn" title="Switch between dark and light mode">Light</button>
    <button id="helpBtn" class="btn help-btn" title="Help (Esc closes)">Help</button>
  </div>
</header>
<main>
  <p class="version"><b>This is the first version of the processor.</b> One clock runs one whole instruction (RV32I). The current processor has a 5-stage pipeline, multiply and divide, and other timing: it is described in the <a href="../GUIDE.html">guide</a>.</p>
  <section class="panel diagpanel">
    <div class="tabs">
      <label class="toggle"><input id="hlOn" type="checkbox" checked> Dim unused parts</label>
      <span class="hint">Click a block for details. Hover a wire for its name.</span>
    </div>
    <div class="diagwrap">
      <div id="diagram"></div>
      <div id="details"></div>
    </div>
    <div class="controls">
      <div class="group">
        <button id="reset" class="btn" title="One clock of reset (registers and data memory are kept)">Reset</button>
        <button id="step" class="btn" title="One clock = one instruction">Step</button>
        <button id="run" class="btn primary">Run</button>
        <button id="ff" class="btn" title="As fast as possible until a stop condition">Fast-forward</button>
      </div>
      <div class="group">
        <span class="lbl">Speed</span>
        <input id="speed" type="range" min="0" max="${nn.length-1}" value="3">
        <span id="speedLabel" class="val"></span><span class="lbl">clk/s</span>
      </div>
      <div class="group">
        <span class="lbl">Stop on</span>
        <label class="toggle"><input id="stopEnd" type="checkbox" checked> end of program</label>
        <span id="bpInfo" class="lbl"></span>
      </div>
      <span id="reason" class="reason"></span>
    </div>
  </section>

  <div class="lower">
    <section class="panel program">
      <div class="phead">
        <h2>Program</h2>
        <select id="prog"></select>
        <div class="seg"><button id="tabCode">Code</button><button id="tabList" class="sel">Listing</button></div>
      </div>
      <div id="codeView" hidden>
        <textarea id="code" spellcheck="false"></textarea>
        <div class="row">
          <button id="asmBtn" class="btn primary">Assemble and load</button>
          <span id="asmMsg" class="lbl"></span>
        </div>
        <div id="asmErr"></div>
      </div>
      <div id="listView">
        <div id="listing"></div>
        <p class="hint">Click a line to set or clear a breakpoint.</p>
      </div>
    </section>

    <section class="panel">
      <h2>Register file</h2>
      <div id="regs" class="regs"></div>
    </section>

  </div>

  <section class="panel">
    <div class="phead">
      <h2>Data memory</h2>
      <span class="lbl">256 words from address 0 | yellow = changed since the last update | outlined = accessed this cycle</span>
    </div>
    <div id="dmem" class="mem"></div>
  </section>
</main>`;var V=null,H=new lt(B(`diagram`),B(`details`));B(`hlOn`).onchange=e=>{H.dim=e.target.checked,V&&H.update(V)};var an=new Worker(new URL(new URL(`worker-DOsUahDf.js`,import.meta.url).href,``+import.meta.url),{type:`module`}),U=e=>an.postMessage(e),W=B(`code`),G=B(`prog`);for(let e of en)G.add(new Option(e.label,e.name));G.add(new Option(`Custom Program`,`custom`));var on=`# My program
    .text
    li    a0, 5
    li    a1, 7
    add   a2, a0, a1
end:
    j     end
`,K=new Uint32Array,q=[],sn=[],J=new Set;function Y(e){B(`codeView`).hidden=e!==`code`,B(`listView`).hidden=e!==`list`,B(`tabCode`).classList.toggle(`sel`,e===`code`),B(`tabList`).classList.toggle(`sel`,e===`list`)}B(`tabCode`).onclick=()=>Y(`code`),B(`tabList`).onclick=()=>Y(`list`);function X(){let e=E(W.value),t=B(`asmErr`);return e.errors.length?(t.innerHTML=e.errors.map(e=>`<div class="err">line ${e.line}: ${z(e.msg)}</div>`).join(``),B(`asmMsg`).textContent=`${e.errors.length} error${e.errors.length>1?`s`:``}, nothing loaded`,Y(`code`),!1):(t.innerHTML=``,B(`asmMsg`).textContent=`${e.words.length} words loaded`,K=e.words,q=e.lines,sn=W.value.split(/\r?\n/),J.clear(),Q(),B(`reason`).textContent=``,ln(),U({type:`load`,words:K}),!0)}function cn(){let e=G.value;W.value=e===`custom`?on:en.find(t=>t.name===e)?.source??``,X()}G.onchange=cn,B(`asmBtn`).onclick=()=>{X()&&Y(`list`)},W.oninput=()=>{G.value!==`custom`&&(G.value=`custom`),on=W.value,B(`asmMsg`).textContent=`edited: press Assemble and load`},W.onkeydown=e=>{if(e.key===`Tab`){e.preventDefault();let t=W.selectionStart,n=W.selectionEnd;W.setRangeText(`    `,t,n,`end`),W.dispatchEvent(new Event(`input`))}e.key===`Enter`&&(e.ctrlKey||e.metaKey)&&(e.preventDefault(),X()&&Y(`list`))};function ln(){let e=B(`listing`);e.innerHTML=``,K.forEach((t,n)=>{let r=n*4,i=document.createElement(`div`);i.className=`line`,i.dataset.addr=String(r);let a=q[n]??0,o=n===0||q[n-1]!==a?(sn[a-1]??``).replace(/#.*$/,``).trim():`  (continued)`;i.innerHTML=`<span class="a">${R(r).slice(5)}</span><span class="s">${z(o)}</span><span class="d">${z(l(t,r))}</span>`,i.title=`${R(t)}  ${l(t,r)}`,i.onclick=()=>{J.has(r)?J.delete(r):J.add(r),i.classList.toggle(`bp`,J.has(r)),Q()},e.appendChild(i)})}var un=null;function dn(e,t){un?.classList.remove(`pc`);let n=B(`listing`).querySelector(`[data-addr="${e}"]`);if(n&&(n.classList.add(`pc`),t&&!B(`listView`).hidden)){let e=B(`listing`),t=n.offsetTop-e.offsetTop;(t<e.scrollTop||t+n.offsetHeight>e.scrollTop+e.clientHeight)&&(e.scrollTop=t-e.clientHeight/3)}un=n}var Z=()=>nn[Number(B(`speed`).value)]??1e3;function Q(){U({type:`stops`,breakpoints:[...J],onEnd:B(`stopEnd`).checked}),B(`bpInfo`).textContent=J.size?`${J.size} breakpoint${J.size>1?`s`:``}`:``}var $=()=>{B(`reason`).textContent=``};B(`reset`).onclick=()=>{$(),U({type:`reset`})},B(`step`).onclick=()=>{$(),U({type:`step`})},B(`run`).onclick=()=>{V&&V.mode!==`idle`?U({type:`pause`}):($(),U({type:`run`,rate:Z()}))},B(`ff`).onclick=()=>{$(),U({type:`ff`})};var er=B(`speed`),tr=()=>{B(`speedLabel`).textContent=rn(Z())};er.oninput=()=>{tr(),V?.mode===`run`&&U({type:`setRate`,rate:Z()})},tr(),B(`stopEnd`).onchange=Q;var nr=[],rr=[];{let e=document.createElement(`table`),t=e.createTHead().insertRow();t.insertCell().textContent=`address`;for(let e=0;e<8;e++)t.insertCell().textContent=`+`+(e*4).toString(16).toUpperCase();let n=e.createTBody();for(let e=0;e<32;e++){let t=n.insertRow();t.insertCell().textContent=`0x`+R(e*8*4);for(let n=0;n<8;n++){let r=t.insertCell();r.textContent=`00000000`,r.title=`0x`+R((e*8+n)*4),nr.push(r)}}B(`dmem`).appendChild(e)}function ir(e){let t=e.now,n=t.dmemRead||t.dmemByteEn!==0?t.dmemAddr>>>2&255:-1;e.dmem.forEach((e,t)=>{let r=nr[t];if(!r)return;let i=R(e);r.textContent!==i&&(r.textContent=i),r.classList.toggle(`changed`,rr.length>0&&rr[t]!==e),r.classList.toggle(`zero`,e===0),r.classList.toggle(`access`,t===n)}),rr=e.dmem}var ar=Array(32).fill(0);function or(e){B(`cycle`).textContent=e.cycle.toLocaleString(`en-US`),B(`rate`).textContent=e.mode===`idle`?`-`:rn(e.speed)+` clk/s`;let t=B(`mode`);t.textContent=e.rst?`reset`:e.mode===`idle`?`paused`:e.mode===`run`?`running`:`fast-forward`,t.dataset.state=e.rst?`reset`:e.mode;let n=e.mode!==`idle`;B(`run`).textContent=n?`Pause`:`Run`,B(`ff`).toggleAttribute(`disabled`,n),B(`step`).toggleAttribute(`disabled`,n),dn(e.pc,e.mode!==`ff`);let r=``;for(let t=0;t<32;t++){let n=e.regs[t]??0,i=(n===ar[t]?``:` changed`)+(e.now.regWriteEn&&e.now.rd===t&&t!==0?` dest`:``);r+=`<div class="reg${i}" title="x${t} = ${n|0} (signed), ${n>>>0} (unsigned)"><span class="n">x${t}</span><span class="abi">${tn[t]}</span><span class="v">${R(n)}</span></div>`}B(`regs`).innerHTML=r,ar=e.regs,ir(e)}an.onmessage=e=>{let t=e.data;t.type===`snapshot`?(V=t.snap,or(t.snap),H.update(t.snap)):B(`reason`).textContent=`Stopped: `+t.reason},function(e){let t=document.createElement(`div`);t.className=`help-overlay`,t.hidden=!0,t.innerHTML=`
    <div class="help-panel" role="dialog" aria-label="Help">
      <div class="help-head">
        <h2>Help</h2>
        <input class="help-search" type="search" placeholder="Search: a block, signal, register or panel">
        <button class="close" title="Close (Esc)">x</button>
      </div>
      <div class="help-body">
        <nav class="help-toc"></nav>
        <div class="help-content"></div>
      </div>
    </div>`,document.body.appendChild(t);let n=t.querySelector(`.help-toc`),r=t.querySelector(`.help-content`),i=t.querySelector(`.help-search`),a=[];for(let e of ut){let t=document.createElement(`section`);t.innerHTML=`<h3>${e.title}</h3>${e.html}`,r.appendChild(t);let i=document.createElement(`button`);i.textContent=e.title,i.onclick=()=>t.scrollIntoView({block:`start`}),n.appendChild(i),a.push({s:e,sec:t,link:i,text:t.textContent?.toLowerCase()??``})}let o=document.createElement(`p`);o.className=`hint`,o.textContent=`Nothing found.`,r.appendChild(o);let s=()=>{let e=i.value.trim().toLowerCase(),t=0;for(let n of a){let r=e===``||n.text.includes(e)||n.s.title.toLowerCase().includes(e);n.sec.hidden=!r,n.link.hidden=!r,r&&t++,n.sec.querySelectorAll(`tr, li`).forEach(t=>t.classList.toggle(`hit`,e!==``&&(t.textContent??``).toLowerCase().includes(e)))}o.hidden=t>0,r.scrollTop=0};i.oninput=s,s();let c=()=>{t.hidden=!1,i.focus(),i.select()},l=()=>{t.hidden=!0,e.focus()};e.onclick=c,t.querySelector(`.close`).onclick=l,t.addEventListener(`click`,e=>{e.target===t&&l()}),document.addEventListener(`keydown`,e=>{e.key===`Escape`&&!t.hidden&&(e.preventDefault(),l())})}(B(`helpBtn`));function sr(e){document.documentElement.dataset.theme=e,B(`themeBtn`).textContent=e===`dark`?`Light`:`Dark`;try{localStorage.setItem(`single-cycle-theme`,e)}catch{}}var cr=null;try{cr=localStorage.getItem(`single-cycle-theme`)}catch{cr=null}sr(cr===`light`?`light`:`dark`),B(`themeBtn`).onclick=()=>sr(document.documentElement.dataset.theme===`light`?`dark`:`light`),cn();