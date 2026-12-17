import { combine, stroke as dab, composite, coverage, trim, removalMatte } from './moon.js'
import { sticker, icons } from './art.js'

const $=id=>document.getElementById(id)
const surface=$('display'), ctx=surface.getContext('2d')
const plate=document.createElement('canvas')
const painter=plate.getContext('2d')
const check=document.createElement('canvas')
check.width=check.height=20
const checker=check.getContext('2d')
checker.fillStyle='#d9dbe0';checker.fillRect(0,0,20,20)
checker.fillStyle='#fafafa';checker.fillRect(0,0,10,10);checker.fillRect(10,10,10,10)
const pattern=ctx.createPattern(check,'repeat')
let width,height,pixels,image,blank,state,worker,serial=0,loading=0,opening=false
let mode=0,view='mask',tool='wand',scale=1,dx=0,dy=0,space=false,gesture=null,hover=null
let adjusted, advice, edgeRun=0, edgeDelay=0, computing=false
let undo=[],redo=[],pending=0,idle=0,warning=0,timer=0,sliding=false
const tools={
  wand:['魔棒','点选要去掉的背景。添加保护点，检查主体是否被误选。'],
  guard:['保护点','点选要保留的细节，再点标记可移除。魔棒、杂点清理和边缘调整都会检查这些点。'],
  erase:['去除画笔','涂抹要删除的部分。完成后，已选的区域会固定下来。'],
  restore:['恢复画笔','涂抹要恢复的部分，找回原图中的颜色和透明度。'],
  pan:['平移','拖动图片，滚轮缩放。双击画布可重新适应窗口。']
}
const drawing=()=>tool==='erase'||tool==='restore'
const clamp=(v,a,b)=>Math.min(b,Math.max(a,v))
const ui=(name,value)=>document.querySelectorAll('[data-'+name+']').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset[name]===String(value))))
const alpha=i=>pixels[4*i+3]
const index=(x,y)=>Math.floor(x)+Math.floor(y)*width
const point=i=>[dx+(i%width+.5)*scale,dy+(Math.floor(i/width)+.5)*scale]

function notice(message,ms=3800){
  clearTimeout(timer)
  $('note').hidden=!message
  $('note').textContent=message
  if(message && ms)timer=setTimeout(()=>notice(''),ms)
}

function save(){
  undo.push(state)
  // Two full-size masks can be retained per edit.
  const limit=clamp(Math.floor(64000000/(width*height)),2,40)
  if(undo.length>limit)undo.shift()
  redo=[]
}
function restore(to,from){
  if(!from.length || gesture || pending)return
  cancel()
  to.push(state)
  state=from.pop()
  adjusted=null
  selectView('mask')
  sync()
}
function empty(mask){
  return {specks:state?.specks??false,offset:state?.offset??0,feather:state?.feather??0,mask,base:mask,seed:-1,protect:[],safe:100,hit:-1,peak:-1,path:[],op:0,tolerance:state?.tolerance??26}
}

// In subtract mode a larger wand restores more of the original. Lowering
// its tolerance can *remove* a guard. A union cannot undo an earlier hit.
function canApplySafe(){
  const {seed,protect,safe,op,base,tolerance}=state
  return !pending&&seed>=0&&protect.length>0&&op!==2&&safe>=0&&safe!==tolerance&&
    !(op===1&&protect.some(i=>base[i]))
}
function report(){
  const {seed,protect,hit,safe,mask,op}=state
  let title='尚未设置起点',detail='用魔棒点选背景，或按 W 切换到魔棒。',tone=''
  if(pending){
    title='正在计算选区…';detail='仍可缩放和平移画面。'
  }else if(seed>=0){
    if(!protect.length){
      title='普通魔棒'
      detail='按 P 切换到保护点工具，再点要保留的位置。'
    }else if(op===2){
      if(protect.some(i=>mask[i])){
        title='仍有保护点在去除区';tone='alert'
        detail='减去模式会恢复魔棒选中的区域。尝试提高容差，或用恢复画笔修正。'
      }else{
        title='减去后保护点完整';tone='good'
        detail='魔棒选中的部分已从去除区扣除。调低容差可能使保护点重新被去除。'
      }
    }else if(op===1&&protect.some(i=>state.base[i])){
      title='已有选区覆盖保护点';tone='alert'
      detail='添加模式无法恢复之前选中的像素。可用恢复画笔修正，或切到减去模式再点选。'
    }else if(safe<0){
      title='容差为 0 仍然连通';tone='alert'
      detail='整条路径与起点同色，无法再降低容差。请用恢复画笔修正。'
    }else if(hit>=0){
      title='魔棒触及保护点';tone='alert'
      detail='虚线显示连通路径。当前最高安全容差为 '+safe+'。'
    }else{
      title='魔棒未触及保护点';tone='good'
      detail='最高安全容差为 '+safe+'。请在效果视图检查其余区域。'
    }
  }
  if(seed<0&&protect.length){
    title='已标记保留细节'
    detail='清理时会保留这些点所在的小块。用魔棒点背景可检查连通路径。'
    if(protect.some(i=>mask[i])){
      title='已有选区覆盖保护点';tone='alert'
      detail='可用恢复画笔修正选区。'
    }
  }
  if(adjusted&&advice?.[0]>0&&!pending){
    title='最终选区影响保护点';tone='alert'
    detail='请检查「边缘调整」的修正建议或用恢复画笔修正。'
  }
  $('status').textContent=title
  $('detail').textContent=detail
  $('status').parentElement.dataset.tone=tone
  const locate=$('locate')
  locate.hidden=!!pending||op===2||state.peak<0
  if(!locate.hidden){
    locate.textContent='定位临界像素 ('+state.peak%width+', '+Math.floor(state.peak/width)+')'
    locate.title='容差从 '+safe+' 增至 '+(safe+1)+' 时，这条路径连通。'
  }
  $('safe').disabled=!canApplySafe()
  $('clearPoints').disabled=!!pending||!protect.length
  $('count').textContent=protect.length
  $('exportMatte').disabled=$('export').disabled=opening||!!pending||computing
  $('resetEdge').disabled=!!pending||(!state.offset&&!state.feather)
  $('specks').checked=state.specks
  $('specks').disabled=$('offset').disabled=$('feather').disabled=!!pending
  $('offset').value=state.offset
  $('feather').value=state.feather
  $('shift').textContent=(state.offset>0?'+':'')+state.offset+' px'
  $('soft').textContent=state.feather+' px'
  $('undo').disabled=!!pending||!undo.length
  $('redo').disabled=!!pending||!redo.length
  $('clear').disabled=!!pending
  $('invert').disabled=!!pending
}
function sync(){
  $('tolerance').value=state.tolerance
  $('amount').textContent=state.tolerance
  report()
}

function cancelEdges(){
  ++edgeRun
  clearTimeout(edgeDelay)
  clearTimeout(warning)
  $('fixEdge').hidden=$('edgeNotice').hidden=$('speckCount').hidden=true
  computing=false
  adjusted=null
  advice=null
}
function cancel(){
  cancelEdges()
  ++serial
  pending=0
  clearTimeout(idle)
  clearTimeout(warning)
  sliding=false
}
function run(delay=0){
  clearTimeout(idle)
  clearTimeout(warning)
  cancelEdges()
  const id=++serial
  if(state.seed<0){pending=0;sync();render();return}
  pending=id
  report()
  idle=setTimeout(()=>{
    worker.postMessage({id,seed:state.seed,protect:Int32Array.from(state.protect),tolerance:state.tolerance})
    warning=setTimeout(()=>{
      if(id===pending)fail('计算超时，请尝试较小的图片。')
    },45000)
  },delay)
}
function fail(message){
  cancel()
  state={...empty(state.mask),offset:0,feather:0,specks:false}
  worker.terminate()
  startWorker()
  sync()
  render()
  notice(message)
}
function startWorker(){
  worker=new Worker(new URL('./worker.js',import.meta.url),{type:'module'})
  worker.postMessage({rgba:pixels,width,height})
  worker.onerror=()=>{
    cancel()
    state={...empty(state.mask),offset:0,feather:0,specks:false}
    sync()
    render()
    notice('无法加载选区工具。请重新打开完整的离线版，或使用新版浏览器。',0)
  }
  worker.onmessage=({data})=>{
    if(data.edgeId!==undefined){
      if(data.edgeId!==edgeRun)return
      computing=false
      clearTimeout(warning)
      if(data.error||data.result?.length!==width*height){
        state={...state,offset:0,feather:0,specks:false}
        notice('边缘处理失败，已恢复原选区。请减小图片尺寸。')
      }else {adjusted=data.result;advice=data.advice}
      sync();render()
      return
    }
    if(data.id!==pending)return
    if(data.error){fail('计算失败，'+data.error);return}
    pending=0
    clearTimeout(warning)
    const {safe,hit,peak,path}=data
    // Replacement can adopt the worker's transferred buffer directly.
    // All subsequent edits copy before writing, preserving undo history.
    const mask=state.op===0?data.mask:combine(state.base,data.mask,state.op)
    cancelEdges()
    state={...state,safe,hit,peak,path,mask}
    sync();render()
  }
}

function marker(i,text,fill){
  const [x,y]=point(i)
  ctx.fillStyle=fill;ctx.strokeStyle='#fff';ctx.lineWidth=2
  ctx.beginPath();ctx.arc(x,y,12,0,Math.PI*2);ctx.fill();ctx.stroke()
  ctx.fillStyle='white';ctx.font='bold 13px system-ui';ctx.textAlign='center';ctx.textBaseline='middle';ctx.fillText(text,x,y)
}
function adjust(offset,feather,specks=state.specks){
  if(pending||gesture)return sync()
  if(!sliding)save()
  sliding=true
  state={...state,offset,feather,specks}
  cancelEdges()
  sync()
  render()
}

for(const key of ['offset','feather']){
  $(key).oninput=()=>adjust(+$('offset').value,+$('feather').value)
  $(key).onchange=()=>{sliding=false}
}
$('specks').onchange=()=>{adjust(state.offset,state.feather,$('specks').checked);sliding=false}
$('resetEdge').onclick=()=>{adjust(0,0);sliding=false}
$('fixEdge').onclick=()=>{if(advice&&advice[2]>=-32)adjust(advice[2],state.feather);sliding=false}

function render(){
  if(!state)return
  const enabled=!!(state.offset||state.feather||state.specks)
  const hint=$('edgeNotice')
  const repair=$('fixEdge')
  repair.hidden=true
  hint.hidden=true
  if(enabled&&!adjusted&&gesture?.value===undefined&&!computing&&!pending){
    computing=true
    const edgeId=++edgeRun
    edgeDelay=setTimeout(()=>{
      const {mask,protect,offset,feather,specks}=state
      worker.postMessage({edgeId,mask,protect:Int32Array.from(protect),offset,feather,maxArea:specks?16:0})
      warning=setTimeout(()=>{
        if(computing&&edgeId===edgeRun)fail('边缘处理超时，已恢复原选区。')
      },45000)
    },55)
    report()
  }
  const mask=adjusted??state.mask
  const count=$('speckCount')
  count.hidden=!state.specks||!advice||!!pending
  if(!count.hidden)count.textContent=advice[3]?'已清理 '+advice[3]+' 处，共 '+advice[4]+' 像素。':'没有可清理的小点。'
  if(computing){
    hint.textContent='正在更新边缘…'
    hint.hidden=false
  }else if(adjusted&&advice?.[0]>0&&!pending){
    hint.hidden=false
    const [count,,limit]=advice
    hint.textContent='当前结果会影响 '+count+' 个保护点。'
    if(limit>=-32){
      repair.hidden=false
      repair.textContent='保护这些点，调整到 '+(limit>0?'+':'')+limit+' px'
    }else hint.textContent+='请减小羽化或修正选区。'
  }
  const output=view==='source'?pixels:
    view==='matte'?removalMatte(pixels,mask):composite(pixels,mask,view==='mask')
  const clamped=new Uint8ClampedArray(output.buffer,output.byteOffset,output.length)
  painter.putImageData(new ImageData(clamped,width,height),0,0)
  $('coverage').textContent='去除 '+(coverage(pixels,mask)/10).toFixed(1)+'%'
  draw()
}
function draw(){
  if(!state)return
  const w=surface.clientWidth,h=surface.clientHeight
  ctx.setTransform(surface.width/w,0,0,surface.height/h,0,0)
  ctx.clearRect(0,0,w,h)
  ctx.save()
  ctx.beginPath();ctx.rect(dx,dy,width*scale,height*scale);ctx.clip()
  ctx.fillStyle=pattern;ctx.fillRect(0,0,w,h)
  ctx.imageSmoothingEnabled=scale<2
  ctx.drawImage(plate,dx,dy,width*scale,height*scale)
  if(view==='mask'&&state.op!==2&&state.path.length&&!pending){
    ctx.beginPath()
    for(const i of state.path)ctx.lineTo(...point(i))
    ctx.lineWidth=3.5;ctx.strokeStyle='#fff5dc';ctx.stroke()
    ctx.setLineDash([5,4]);ctx.lineWidth=2.4;ctx.strokeStyle='#be431f';ctx.stroke()
  }
  ctx.restore()
  if(view==='mask'){
    if(state.seed>=0)marker(state.seed,'A','#653ac2')
    for(const i of state.protect)marker(i,'B','#086e63')
    if(!pending&&state.op!==2&&state.peak>=0){
      const [x,y]=point(state.peak)
      const r=Math.max(6,scale*.65)
      ctx.beginPath()
      ctx.arc(x,y,r,0,Math.PI*2)
      ctx.lineWidth=5;ctx.strokeStyle='#41251d';ctx.stroke()
      ctx.lineWidth=2.5;ctx.strokeStyle='#ffcf72';ctx.stroke()
    }
    if(hover&&drawing()&&!space){
      ctx.beginPath();ctx.arc(...hover,+$('radius').value*scale/2,0,Math.PI*2)
      ctx.lineWidth=3;ctx.strokeStyle='#3339';ctx.stroke()
      ctx.lineWidth=1.5;ctx.strokeStyle='#fff';ctx.stroke()
    }
  }
  $('fit').textContent=Number((scale*100).toFixed(1))+'%'
}
const fitScale=()=>Math.max(.0001,Math.min((surface.clientWidth-34)/width,(surface.clientHeight-34)/height,4))
function fit(){
  scale=fitScale()
  dx=(surface.clientWidth-width*scale)/2;dy=(surface.clientHeight-height*scale)/2
  draw()
}
function locateLeak(){
  if(gesture||pending||state.op===2||state.peak<0)return
  const x=state.peak%width,y=Math.floor(state.peak/width)
  scale=Math.max(12,scale)
  dx=surface.clientWidth/2-(x+.5)*scale
  dy=surface.clientHeight/2-(y+.5)*scale
  selectView('mask')
  surface.scrollIntoView({block:'nearest'})
  notice('临界像素 ('+x+', '+y+') · 容差达到 '+(state.safe+1)+' 时连通。点下方缩放比例返回全图。',5200)
}
function zoom(factor,x=surface.clientWidth/2,y=surface.clientHeight/2){
  if(gesture)return
  const next=clamp(scale*factor,fitScale()*.4,32)
  dx=x-(x-dx)*next/scale
  dy=y-(y-dy)*next/scale
  scale=next
  draw()
}
new ResizeObserver(()=>{
  const ratio=Math.min(devicePixelRatio,2)
  surface.width=Math.round(surface.clientWidth*ratio)
  surface.height=Math.round(surface.clientHeight*ratio)
  if(state)fit()
}).observe(surface)
function selectView(next){
  view=next;ui('view',next)
  $('matteKey').hidden=view!=='matte'
  $('selectionKey').hidden=view==='matte'
  render()
}
function selectTool(next){
  if(gesture)return
  tool=next;ui('tool',tool)
  $('title').textContent=tools[next][0]
  $('instruction').textContent=tools[next][1]
  $('brushControls').hidden=!drawing()
  surface.style.cursor=next==='pan'?'grab':'crosshair'
  if(next!=='pan'&&view!=='mask')selectView('mask')
  draw()
}

function setup(source,w,h,name,demo=false){
  const input=document.createElement('canvas')
  input.width=w;input.height=h
  const ic=input.getContext('2d')
  ic.drawImage(source,0,0)
  const bytes=ic.getImageData(0,0,w,h).data
  input.width=0
  cancel()
  gesture=null;hover=null;undo=[];redo=[]
  worker?.terminate()
  pixels=new Uint8Array(bytes.buffer)
  width=w;height=h;image=name
  plate.width=w;plate.height=h
  blank=new Uint8Array(w*h)
  state={...empty(blank),tolerance:26,offset:0,feather:0,specks:false}
  $('trim').checked=false
  $('filename').textContent=name
  $('dimensions').textContent=w+' × '+h
  startWorker()
  notice('')
  mode=0;ui('mode',mode)
  selectTool('wand')
  if(demo){
    state.seed=index(122,313)
    state.protect=[index(393,382)]
  }
  selectView('mask');fit();sync()
  if(demo)run()
}
async function openFile(file){
  if(!file)return
  // Even a rejected new file supersedes an earlier slow decode. Keep the
  // previous editor state alive until the new bitmap is known to be usable.
  const version=++loading
  let bitmap
  try{
    if(!['image/png','image/jpeg','image/webp'].includes(file.type))return notice('请选择 PNG、JPEG 或 WebP 图片。')
    if(file.size>32*1024*1024)return notice('文件超过 32 MiB，请改用较小的图片。')
    opening=true
    report()
    notice('正在打开图片…',0)
    bitmap=await createImageBitmap(file)
    if(version!==loading)return
    const {width:w,height:h}=bitmap
    if(w*h>4096*4096||Math.max(w,h)>8192)return notice('图片超出限制。请使用 4096 × 4096 像素总量以内，且最长边不超过 8192 像素的图片。',6500)
    setup(bitmap,w,h,file.name||'粘贴的图片')
  }catch{
    if(version===loading)notice('无法解码此图片，请尝试较小的 PNG 或 JPEG 文件。')
  }finally{
    bitmap?.close()
    if(version===loading){
      opening=false
      report()
    }
  }
}
function demo(){
  ++loading
  opening=false
  setup(sticker(),800,600,'星际邮差 · 示例',true)
}
function download(matte=false){
  if(opening||pending||computing||!state||gesture)return
  const mask=adjusted??state.mask
  let rgba=matte?removalMatte(pixels,mask):composite(pixels,mask,false)
  let w=width,h=height
  if(!matte&&$('trim').checked){
    const bounds=new Int32Array(4)
    rgba=trim(rgba,width,height,0,bounds)
    w=bounds[2];h=bounds[3]
    if(!w||!h)return notice('图像已完全透明。请恢复部分内容，或取消裁掉透明空边。')
  }
  const canvas=document.createElement('canvas')
  canvas.width=w;canvas.height=h
  const out=canvas.getContext('2d')
  out.putImageData(new ImageData(new Uint8ClampedArray(rgba.buffer,rgba.byteOffset,rgba.length),w,h),0,0)
  const name=image.replace(/\.[^.]+$/,'')+(matte?'-mask.png':'-moonwand.png')
  canvas.toBlob(blob=>{
    canvas.width=0
    if(!blob)return notice('导出失败，请检查可用内存。')
    const a=document.createElement('a')
    a.href=URL.createObjectURL(blob)
    a.download=name
    a.click()
    setTimeout(()=>URL.revokeObjectURL(a.href),30000)
  },'image/png')
}

function tap(x,y){
  if(pending)return notice('请等待本次选区计算完成。')
  const i=index(x,y)
  if(tool==='guard'){
    const old=state.protect.findIndex(j=>Math.hypot(j%width+.5-x,Math.floor(j/width)+.5-y)*scale<=12)
    if(old<0&&state.protect.length>=32)return notice('最多可放置 32 个保护点。')
    if(old<0&&!alpha(i))return notice('请在可见内容上放置保护点。')
    if(old<0&&i===state.seed)return notice('请在魔棒起点之外选择保护点。')
    save()
    const protect=state.protect.slice()
    if(old<0)protect.push(i)
    else protect.splice(old,1)
    state={...state,protect}
  }else{
    if(!alpha(i))return notice('请点选有颜色的像素。')
    if(state.protect.includes(i))return notice('请在保护点以外选择魔棒起点。')
    save()
    state={...state,seed:i,op:mode,base:mode===0?blank:state.mask}
  }
  run();draw()
}

function stroke(x,y){
  const {px,py,value,r}=gesture
  dab(state.mask,width,height,px,py,x,y,Math.round(2*r),value===255)
  gesture.px=x;gesture.py=y
  if(!gesture.paint)gesture.paint=requestAnimationFrame(()=>{
    if(gesture)gesture.paint=0
    render()
  })
}
function pos(e){
  const box=surface.getBoundingClientRect()
  return [e.clientX-box.left,e.clientY-box.top]
}
surface.onpointerdown=e=>{
  if(!state||gesture||e.button>1)return
  const [u,v]=pos(e)
  const x=(u-dx)/scale,y=(v-dy)/scale
  if(tool==='pan'||e.button===1||space){
    // A real drag takes focus away from the last clicked button. If there
    // is no drag, Space still activates keyboard-focused controls normally.
    if(space)surface.focus({preventScroll:true})
    if(e.button===1)e.preventDefault()
    gesture={id:e.pointerId,pan:true,x:u-dx,y:v-dy}
    surface.style.cursor='grabbing'
  }else{
    if(x<0||x>=width||y<0||y>=height)return
    if(view!=='mask')selectView('mask')
    if(!drawing())return tap(x,y)
    if(pending)return notice('请等待选区计算完成。')
    save()
    cancelEdges()
    state={...empty(state.mask.slice()),protect:state.protect}
    gesture={id:e.pointerId,px:x,py:y,value:tool==='erase'?255:0,r:+$('radius').value/2}
    stroke(x,y)
    sync()
  }
  surface.setPointerCapture(e.pointerId)
}
surface.onpointermove=e=>{
  if(!state||gesture&&gesture.id!==e.pointerId)return
  const [u,v]=pos(e)
  hover=[u,v]
  if(gesture?.pan){
    dx=clamp(u-gesture.x,8-width*scale,surface.clientWidth-8)
    dy=clamp(v-gesture.y,8-height*scale,surface.clientHeight-8)
    draw()
  }else if(gesture)stroke(clamp((u-dx)/scale,0,width),clamp((v-dy)/scale,0,height))
  else if(drawing())draw()
}
surface.onpointerleave=()=>{hover=null;draw()}
surface.onlostpointercapture=e=>{
  if(gesture?.id!==e.pointerId)return
  const painted=gesture.value!==undefined
  gesture=null
  if(painted&&(state.offset||state.feather||state.specks))render()
  surface.style.cursor=tool==='pan'?'grab':'crosshair'
}
surface.ondblclick=()=>{if(tool==='pan')fit()}
surface.addEventListener('wheel',e=>{
  e.preventDefault()
  zoom(Math.exp(-clamp(e.deltaY,-160,160)*.002),...pos(e))
},{passive:false})

function tolerance(t){
  if(gesture)return
  if(!sliding&&!pending)save()
  sliding=true
  state={...state,tolerance:t}
  $('amount').textContent=t
  $('tolerance').value=t
  run(75)
}
$('tolerance').oninput=e=>tolerance(+e.target.value)
$('tolerance').onchange=()=>{sliding=false}
$('safe').onclick=()=>{if(canApplySafe())tolerance(state.safe);sliding=false}
$('clearPoints').onclick=()=>{
  if(pending||gesture)return
  save();state={...state,protect:[]};run();draw()
}
$('clear').onclick=()=>{
  if(pending||gesture)return
  save()
  cancel()
  state={...empty(blank),offset:0,feather:0,specks:false}
  selectView('mask')
  selectTool('wand')
  sync()
}
$('invert').onclick=()=>{
  if(pending||gesture)return notice('请先完成当前操作。')
  save()
  cancelEdges()
  state={...empty(combine(state.mask,blank,3)),protect:state.protect}
  selectView('mask');sync()
}
$('radius').oninput=()=>{$('size').textContent=$('radius').value+' px'}
$('radius').oninput()
$('out').onclick=()=>zoom(.8)
$('in').onclick=()=>zoom(1.25)
$('fit').onclick=$('frame').onclick=()=>{fit();notice('')}
$('locate').onclick=locateLeak
$('undo').onclick=()=>restore(redo,undo)
$('redo').onclick=()=>restore(undo,redo)
$('demo').onclick=demo
$('open').onclick=()=>$('file').click()
$('file').onchange=e=>{openFile(e.target.files[0]);e.target.value=''}
$('export').onclick=()=>download()
$('exportMatte').onclick=()=>download(true)
$('help').onclick=()=>$('guide').showModal()
for(const button of document.querySelectorAll('[data-tool]'))button.onclick=()=>selectTool(button.dataset.tool)
for(const button of document.querySelectorAll('[data-view]'))button.onclick=()=>selectView(button.dataset.view)
for(const button of document.querySelectorAll('[data-mode]'))button.onclick=()=>{
  mode=+button.dataset.mode;ui('mode',mode);selectTool('wand')
}
window.addEventListener('dragover',e=>{e.preventDefault();document.body.classList.add('drag')})
window.addEventListener('dragleave',e=>{if(!e.relatedTarget)document.body.classList.remove('drag')})
window.addEventListener('drop',e=>{
  e.preventDefault();document.body.classList.remove('drag');openFile(e.dataTransfer.files[0])
})
window.addEventListener('paste',e=>openFile(e.clipboardData?.files[0]))
window.addEventListener('keydown',e=>{
  if($('guide').open||e.altKey)return
  const key=e.key.toLowerCase()
  if(key===' '&&!e.ctrlKey&&!e.metaKey){
    space=true
    if(!e.target.matches('button,input[type=checkbox]'))e.preventDefault()
    return
  }
  if(gesture)return
  if(e.metaKey||e.ctrlKey){
    if(key==='z'||key==='y'){
      e.preventDefault()
      if(key==='y'||e.shiftKey)restore(undo,redo)
      else restore(redo,undo)
    }
    return
  }
  const mapped={w:'wand',p:'guard',e:'erase',r:'restore',h:'pan'}[key]
  if(mapped)selectTool(mapped)
})
window.addEventListener('keyup',e=>{if(e.key===' '){space=false;draw()}})
window.addEventListener('blur',()=>{space=false})
icons()
demo()
