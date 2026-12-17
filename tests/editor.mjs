import { chromium } from 'playwright'
import { strict as assert } from 'node:assert'
import { existsSync } from 'node:fs'
import { readFile, mkdir } from 'node:fs/promises'
import { pathToFileURL } from 'node:url'
import { resolve } from 'node:path'

const channel=process.env.MOONWAND_CHANNEL || (
  process.platform==='win32' && !existsSync(chromium.executablePath()) ? 'msedge' : undefined)
const browser=await chromium.launch({headless:true,channel})
const errors=[]
try {
  const page=await browser.newPage({viewport:{width:1360,height:826},acceptDownloads:true})
  page.on('pageerror',e=>errors.push(e.message))
  page.on('console',entry=>{if(entry.type()==='error') errors.push(entry.text())})
  page.setDefaultTimeout(8000)
  await mkdir('test-results',{recursive:true})
  await page.goto(pathToFileURL(resolve('dist/index.html')).href)
  const text=id=>page.locator('#'+id).innerText()
  const click=selector=>page.locator(selector).click()
  const ready=()=>page.waitForFunction(()=>!document.querySelector('#export').disabled)
  const snap=name=>page.screenshot({path:'test-results/'+name+'.png',fullPage:true})
  const download=async positions=>{
    const next=page.waitForEvent('download')
    await click('#export')
    const file=await next
    assert.ok(file.suggestedFilename().endsWith('-moonwand.png'))
    const buffer=await readFile(await file.path())
    assert.equal(buffer.toString('hex',0,8),'89504e470d0a1a0a')
    return page.evaluate(async ({data,positions})=>{
      const bytes=Uint8Array.from(atob(data),c=>c.charCodeAt(0))
      const bitmap=await createImageBitmap(new Blob([bytes],{type:'image/png'}))
      const c=document.createElement('canvas')
      c.width=bitmap.width
      c.height=bitmap.height
      const ctx=c.getContext('2d')
      ctx.drawImage(bitmap,0,0)
      return {w:c.width,h:c.height,rgba:positions.map(([x,y])=>[...ctx.getImageData(x,y,1,1).data])}
    },{data:buffer.toString('base64'),positions})
  }
  await ready()
  await snap('editor')
  console.log(await text('status'),await text('detail'),errors)
  assert.equal(await text('status'),'魔棒触及保护点')
  const locs=[[122,313],[393,382],[342,270]]
  const before=await download(locs)
  assert.deepEqual([before.w,before.h],[800,600])
  assert.equal(before.rgba[1][3],0)
  await click('#safe')
  await ready()
  await snap('safe')
  assert.equal(await text('amount'),'17')
  assert.equal(await text('status'),'魔棒未触及保护点')
  const after=await download(locs)
  assert.deepEqual(after.rgba.map(p=>p[3]),[0,255,255])
  assert.deepEqual(after.rgba[1],[254,251,245,255])
  await click('#undo')
  assert.equal(await text('amount'),'26')
  await click('#redo')
  assert.equal(await text('amount'),'17')
  await click('#invert')
  assert.deepEqual((await download(locs)).rgba.map(p=>p[3]),[255,0,0])
  await click('#undo')
  await click('[data-view="result"]')
  await snap('result')
  await click('[data-view="mask"]')
  const sample=await page.evaluate(()=>{
    const c=document.createElement('canvas')
    c.width=120;c.height=80
    const ctx=c.getContext('2d')
    ctx.fillStyle='white';ctx.fillRect(0,0,120,80)
    ctx.fillStyle='black';ctx.fillRect(60,0,1,80)
    ctx.fillStyle='#d2d2d2';ctx.fillRect(60,40,1,1)
    ctx.clearRect(88,40,1,1)
    ctx.fillStyle='rgba(255,0,0,0.5)';ctx.fillRect(88,40,1,1)
    return c.toDataURL().split(',')[1]
  })
  await page.locator('#file').setInputFiles({name:'barrier.png',mimeType:'image/png',buffer:Buffer.from(sample,'base64')})
  await page.getByText('120 × 80',{exact:true}).waitFor()
  const tap=async (x,y)=>{
    const canvas=page.locator('#display')
    const box=await canvas.boundingBox()
    const scale=Math.min((box.width-34)/120,(box.height-34)/80,4)
    await canvas.click({position:{x:box.width/2+(x-60+.5)*scale,y:box.height/2+(y-40+.5)*scale}})
    await ready()
  }
  await tap(15,40)
  await click('[data-tool=guard]')
  await tap(80,40)
  await tap(100,60)
  assert.equal(await text('count'),'2')
  await click('#safe')
  await ready()
  const check=[[15,40],[80,40],[88,40],[60,40],[60,33]]
  const alpha=async()=> (await download(check)).rgba.map(p=>p[3])
  assert.deepEqual(await alpha(),[0,255,128,255,255])
  await click('#clearPoints')
  await ready()
  await click('[data-mode="1"]')
  await tap(80,40)
  assert.deepEqual(await alpha(),[0,0,128,255,255])
  await click('[data-mode="2"]')
  await tap(15,40)
  assert.deepEqual(await alpha(),[255,0,128,255,255])
  await click('[data-tool=erase]')
  await tap(15,40)
  assert.equal((await alpha())[0],0)
  await click('[data-tool=restore]')
  await tap(15,40)
  assert.equal((await alpha())[0],255)
  await click('#demo')
  await ready()
  await page.setViewportSize({width:375,height:812})
  await snap('mobile')
  for (const width of [320,375,768,820,1024,1360]) {
    await page.setViewportSize({width,height:800})
    assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1),'overflow at '+width)
  }
  assert.deepEqual(errors,[])
  console.log('Offline editor passed: example, PNG pixels, history, import, two guards, add/subtract, brushes and responsive layout.')
} finally {
  if(errors.length)console.error(errors)
  await browser.close()
}
