import test from 'node:test'
import assert from 'node:assert/strict'
import {analyze,analyzeForEditor,combine,stroke,leakPixel} from '../web/moon.js'

// Independent oracle: flood from scratch for each tolerance, including zero.
// This deliberately does not use the production priority buckets or path tree.
function flood(data,w,h,seed,t) {
  const out = new Uint8Array(w*h), stack=[seed]
  while(stack.length) {
    const i=stack.pop()
    if (out[i] || !data[4*i+3]) continue
    let d=0
    for(let c=0;c<3;c++) d+=(data[4*i+c]-data[4*seed+c])**2
    if (10000*d>3*255**2*t*t) continue
    out[i]=255
    if (i%w>0) stack.push(i-1)
    if (i%w+1<w) stack.push(i+1)
    if (i>=w) stack.push(i-w)
    if (i+w<w*h) stack.push(i+w)
  }
  return out
}

test('500 seeded random images against exhaustive tolerances and a separate flood fill',()=>{
  let x=0x752583
  const rnd=n=>{x=(Math.imul(x,1664525)+1013904223)>>>0;return Math.floor(n*x/2**32)}
  for(let k=0;k<500;k++) {
    const w=1+rnd(9),h=1+rnd(9),n=w*h,t=rnd(101),seed=rnd(n)
    const guards=Int32Array.from({length:rnd(5)},()=>rnd(n))
    const data=Uint8Array.from({length:4*n},(_,j)=>j%4===3?[0,1,128,255,255,255][rnd(6)]:rnd(256))
    const result=analyze(data,w,h,seed,guards,t)
    assert.ok(result instanceof Int32Array)
    const [safe,hit,len]=result
    assert.equal(result.length,3+len+n)
    const path=result.subarray(3,3+len)
    const mask=result.subarray(3+len)
    const editor=analyzeForEditor(data,w,h,seed,guards,t)
    assert.equal(editor.safe,safe)
    assert.equal(editor.hit,hit)
    assert.deepEqual(editor.path,path)
    assert.deepEqual(editor.mask,Uint8Array.from(mask))
    assert.deepEqual([...mask],[...flood(data,w,h,seed,t)])
    let first=101
    for(let threshold=0;threshold<=100;threshold++) {
      const reached=flood(data,w,h,seed,threshold)
      if(guards.some(i=>reached[i])){ first=threshold; break }
    }
    assert.equal(safe,first-1)
    if (first>t) {
      assert.equal(hit,-1)
      assert.equal(len,0)
      continue
    }
    assert.ok(guards.includes(hit))
    assert.equal(path[0],seed)
    assert.equal(path.at(-1),hit)
    assert.equal(new Set(path).size,len)
    const distance=i=>[0,1,2].reduce((sum,c)=>sum+(data[4*i+c]-data[4*seed+c])**2,0)
    const peak=path.reduce((a,b)=>distance(a)>=distance(b)?a:b,seed)
    assert.equal(leakPixel(data,path),distance(peak)?peak:-1)
    assert.equal(Math.ceil(Math.sqrt(distance(peak)/3)*100/255),first)
    const earliest=flood(data,w,h,seed,first)
    for(const [i,p] of path.entries()) {
      assert.equal(earliest[p],255)
      if(!i) continue
      const prev=path[i-1]
      assert.equal(Math.abs(prev%w-p%w)+Math.abs(Math.floor(prev/w)-Math.floor(p/w)),1)
    }
  }
})

test('a one-pixel wall at x=2049 remains intact on a 4096-wide input',()=>{
  const data=new Uint8Array(4096*4*3).fill(255)
  for(let y=0;y<3;y++) data.fill(210,4*(y*4096+2049),4*(y*4096+2049)+3)
  const result=analyze(data,4096,3,0,Int32Array.of(4095),17)
  assert.deepEqual([...result.subarray(0,3)],[17,-1,0])
  assert.equal(result[3+2048],255)
  assert.equal(result[3+2049],0)
  assert.equal(result[3+4095],0)
})
test('JS mask bridge normalizes nonzero pixels without mutating either source',()=>{
  const a=Uint8Array.of(2,0,0,255),b=Uint8Array.of(0,0,1,255)
  const expected=[[0,0,255,255],[255,0,255,255],[255,0,0,0],[0,255,255,0]]
  expected.forEach((v,op)=>assert.deepEqual(combine(a,b,op),Uint8Array.from(v)))
  assert.deepEqual([...a],[2,0,0,255])
  assert.deepEqual([...b],[0,0,1,255])
})

test('one-pixel drags stamp one cell per column in either direction, including grid lines',()=>{
  const w=13, h=11
  for(let y0=0;y0<h;y0++)for(let y1=0;y1<h;y1++){
    const expected=new Uint8Array(w*h)
    for(let x=0;x<w;x++){
      const row=Math.round((y0*(w-1-x)+y1*x)/(w-1))
      expected[row*w+x]=255
    }
    const mask=new Uint8Array(w*h)
    assert.ok(stroke(mask,w,h,0,y0,w-1,y1,1,true))
    assert.deepEqual(mask,expected)
    stroke(mask,w,h,w-1,y1,0,y0,1,false)
    assert.deepEqual(mask,new Uint8Array(w*h))
  }
})

test('worker mask transfers as one byte per pixel without detaching the source',()=>{
  const width=2048, height=1024, n=width*height
  const pixels=new Uint8Array(4*n).fill(255)
  const frame=analyzeForEditor(pixels,width,height,0,Int32Array.of(width-1),0)
  assert.equal(frame.mask.buffer.byteLength,n)
  assert.equal(frame.path.byteLength,4*width)
  const moved=structuredClone(frame,{transfer:[frame.mask.buffer,frame.path.buffer]})
  assert.equal(frame.mask.byteLength,0)
  assert.equal(pixels.byteLength,4*n)
  assert.equal(moved.mask.at(-1),255)
  assert.equal(moved.path.at(-1),width-1)
  assert.equal(analyzeForEditor(pixels,width,height,n,[],0).mask.length,0)
})
