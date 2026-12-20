import { chromium } from 'playwright'
import { strict as assert } from 'node:assert'
import { existsSync } from 'node:fs'
import { readFile, mkdir } from 'node:fs/promises'
import { pathToFileURL } from 'node:url'
import { resolve } from 'node:path'
import { setTimeout as delay } from 'node:timers/promises'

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
  // Chromium drops rapid downloads after ten in a second. Pace only fast
  // bursts, using completed events so PNG encoding time never counts against us.
  const recentDownloads=[]
  const download=async (positions,matte=false)=>{
    if(recentDownloads.length===10){
      const remaining=1000-(performance.now()-recentDownloads.shift())
      if(remaining>0)await delay(Math.ceil(remaining))
    }
    const [file]=await Promise.all([
      page.waitForEvent('download'),
      click(matte?'#exportMatte':'#export')
    ])
    recentDownloads.push(performance.now())
    assert.ok(file.suggestedFilename().endsWith(matte?'-mask.png':'-moonwand.png'))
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
  await click('#locate')
  assert.equal(await text('fit'),'1200%')
  await snap('detail')
  assert.deepEqual(await download(locs),before,'the locator never changes the selection')
  await click('#fit')
  await click('#safe')
  await ready()
  assert.equal(await page.locator('#locate').isVisible(),false)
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
  // Space must pan immediately after a mouse tool selection, without
  // painting a stroke or changing the undo stack. A keyboard-focused button
  // must still support its normal Space activation.
  const panBox=await page.locator('#display').boundingBox()
  const origin=[panBox.x+panBox.width/2,panBox.y+panBox.height/2]
  const moveAcross=async button=>{
    await page.mouse.move(...origin)
    await page.mouse.down({button})
    await page.mouse.move(origin[0]+55,origin[1]-32,{steps:5})
    await page.mouse.up({button})
    await ready()
  }
  await click('[data-tool=erase]')
  const centerRed=()=>page.locator('#display').evaluate(c=>
    c.getContext('2d').getImageData(Math.floor(c.width/2)+2,Math.floor(c.height/2)+2,1,1).data[0])
  const initialRed=await centerRed()
  assert.ok(initialRed<255,'center starts on the gray barrier')
  const initialCoverage=await text('coverage')
  await page.keyboard.down('Space')
  await moveAcross('left')
  await page.keyboard.up('Space')
  assert.equal(await page.locator('#undo').isDisabled(),true,'temporary pan must not erase')
  assert.equal(await text('coverage'),initialCoverage)
  assert.equal(await centerRed(),255,'panning shifted the barrier away from center')
  assert.equal(await page.locator('[data-tool=erase]').getAttribute('aria-pressed'),'true')
  await moveAcross('middle')
  assert.equal(await page.locator('#undo').isDisabled(),true)
  await click('#fit')
  assert.equal(await centerRed(),initialRed)
  await page.locator('#trim').focus()
  await page.keyboard.press('Space')
  assert.equal(await page.locator('#trim').isChecked(),true)
  await page.keyboard.press('Space')
  await page.locator('[data-tool=wand]').focus()
  await page.keyboard.press('Space')
  assert.equal(await page.locator('[data-tool=wand]').getAttribute('aria-pressed'),'true')
  // With no live wand the guard is only a marker. Applying a stale
  // safe_max of 100 here would make the next wand select the whole image.
  await click('[data-tool=guard]')
  await tap(80,40)
  assert.equal(await page.locator('#safe').isDisabled(),true,'no seed, no safe tolerance')
  await click('[data-tool=wand]')
  await tap(15,40)
  assert.equal(await text('locate'),'定位临界像素 (60, 40)')
  await click('[data-view=result]')
  await click('#locate')
  assert.equal(await page.locator('[data-view=mask]').getAttribute('aria-pressed'),'true')
  assert.equal(await text('fit'),'1200%')
  assert.ok((await text('note')).includes('18 时连通'))
  await click('#fit')
  const restoredPixel=[[80,40]]
  const guardAlpha=async()=> (await download(restoredPixel)).rgba[0][3]
  assert.equal(await guardAlpha(),0)
  await click('[data-mode="1"]')
  await tap(15,40)
  assert.equal(await text('status'),'已有选区覆盖保护点')
  assert.equal(await page.locator('#safe').isDisabled(),true)
  await click('[data-mode="2"]')
  await tap(15,40)
  assert.equal(await guardAlpha(),255)
  assert.equal(await page.locator('#safe').isDisabled(),true,'subtraction restores the guard')
  assert.equal(await text('status'),'减去后保护点完整')
  assert.equal(await page.locator('#locate').isVisible(),false)
  await page.locator('#tolerance').evaluate(el=>{
    el.value='17'
    el.dispatchEvent(new Event('input'))
    el.dispatchEvent(new Event('change'))
  })
  await ready()
  assert.equal(await guardAlpha(),0)
  assert.equal(await text('status'),'仍有保护点在去除区')
  await click('#undo')
  await ready()
  assert.equal(await guardAlpha(),255)
  await click('#clear')
  await click('[data-mode="0"]')
  await tap(15,40)
  await click('[data-tool=guard]')
  await tap(35,40)
  assert.equal(await text('status'),'容差为 0 仍然连通')
  assert.equal(await page.locator('#locate').isVisible(),false)
  await tap(35,40)
  await tap(80,40)
  await tap(100,60)
  assert.equal(await text('count'),'2')
  await click('#safe')
  await ready()
  const check=[[15,40],[80,40],[88,40],[60,40],[60,33]]
  const alpha=async()=> (await download(check)).rgba.map(p=>p[3])
  assert.deepEqual(await alpha(),[0,255,128,255,255])
  // A single white pixel beside the boundary is protected from the raw wand,
  // yet can still become translucent after a one-pixel feather.
  await tap(61,40)
  const slide=async (id,value)=>{
    await page.locator('#'+id).evaluate((el,v)=>{
      el.value=String(v)
      for(const name of ['input','change']) el.dispatchEvent(new Event(name,{bubbles:true}))
    },value)
    await ready()
  }
  const line=async()=> (await download([[58,40],[59,40],[60,40],[61,40]])).rgba.map(p=>p[3])
  await slide('offset',1)
  assert.deepEqual(await line(),[0,0,0,255])
  await slide('feather',1)
  assert.deepEqual(await line(),[0,0,85,170])
  assert.equal(await page.locator('#fixEdge').isVisible(),true)
  await click('#fixEdge')
  await ready()
  assert.equal(await text('shift'),'0 px')
  assert.deepEqual(await line(),[0,85,170,255])
  await click('[data-view=matte]')
  await page.locator('#trim').check()
  const gray=await download([[58,40],[59,40],[60,40],[61,40],[88,40]],true)
  assert.deepEqual([gray.w,gray.h],[120,80],'matte must stay aligned to the source')
  assert.deepEqual(gray.rgba,[255,170,85,0,0].map(v=>[v,v,v,255]))
  await page.locator('#trim').uncheck()
  assert.deepEqual(await line(),[0,85,170,255],'normal export stays RGBA in matte view')
  await click('#undo')
  await ready()
  assert.deepEqual(await line(),[0,0,85,170])
  await slide('offset',-1)
  await slide('feather',0)
  assert.deepEqual(await line(),[0,255,255,255])
  await click('#resetEdge')
  assert.deepEqual(await line(),[0,0,255,255])
  await page.locator('#trim').check()
  const cropped=await download([[0,40],[28,40]])
  assert.deepEqual([cropped.w,cropped.h],[60,80])
  assert.deepEqual(cropped.rgba.map(p=>p[3]),[255,128])
  await page.locator('#trim').uncheck()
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
  // A burst of slider changes, an immediate undo and a new image must
  // invalidate any outstanding background job before PNG export.
  const burst=()=>page.evaluate(()=>{
    const slider=document.querySelector('#offset')
    for(const value of [1,12,-4,2]){
      slider.value=String(value)
      slider.dispatchEvent(new Event('input'))
    }
    slider.dispatchEvent(new Event('change'))
    return document.querySelector('#export').disabled
  })
  assert.equal(await burst(),true)
  await ready()
  assert.equal(await text('shift'),'+2 px')
  await click('#undo')
  await ready()
  assert.equal(await text('shift'),'0 px')
  assert.deepEqual(await alpha(),[255,0,128,255,255])
  // A transparent sprite with two detached details and one large body.
  const sprite=await page.evaluate(()=>{
    const c=document.createElement('canvas')
    c.width=120;c.height=80
    const ctx=c.getContext('2d')
    ctx.fillRect(0,0,20,20)
    ctx.fillRect(65,40,4,4)
    ctx.fillRect(99,60,1,1)
    return c.toDataURL().split(',')[1]
  })
  // Slow decodes must not allow an export of the previous image or
  // supersede a subsequent rejected file. Delay just this File, never
  // the browser's own PNG decoding used by the pixel checks above.
  const importFile=(name,data,mimeType='image/png')=>page.locator('#file').setInputFiles({
    name,mimeType,buffer:Buffer.from(data,'base64')
  })
  await page.evaluate(()=>{
    const decode=window.createImageBitmap.bind(window)
    window.createImageBitmap=(file,...args)=>{
      if(file.name!=='slow.png')return decode(file,...args)
      return new Promise((resolve,reject)=>{
        window.resumeDecode=async()=>{
          try{resolve(await decode(file,...args))}catch(error){reject(error)}
          window.createImageBitmap=decode
        }
      })
    }
  })
  await importFile('slow.png',sprite)
  await page.waitForFunction(()=>!!window.resumeDecode)
  assert.equal(await page.locator('#export').isDisabled(),true,'do not download the old image while opening another')
  assert.equal(await page.locator('#exportMatte').isDisabled(),true)
  await importFile('unsupported.txt','dGV4dA==','text/plain')
  await page.evaluate(()=>window.resumeDecode())
  await ready()
  assert.equal(await text('filename'),'barrier.png','rejected replacement cancels any earlier decode')
  assert.deepEqual(await alpha(),[255,0,128,255,255])
  await importFile('broken.png','dGV4dA==')
  await page.locator('#note').filter({hasText:'无法解码'}).waitFor()
  await ready()
  assert.equal(await text('filename'),'barrier.png')
  assert.deepEqual(await alpha(),[255,0,128,255,255])
  await click('#undo')
  assert.equal((await alpha())[0],0,'keep undo history after a decoding error')
  await click('#redo')
  assert.deepEqual(await alpha(),[255,0,128,255,255])
  await burst()
  await page.locator('#file').setInputFiles({name:'sprite.png',mimeType:'image/png',buffer:Buffer.from(sprite,'base64')})
  await page.getByText('sprite.png',{exact:true}).waitFor()
  await ready()
  assert.equal(await text('shift'),'0 px')
  const parts=async()=> (await download([[0,0],[65,40],[99,60]])).rgba.map(p=>p[3])
  assert.deepEqual(await parts(),[255,255,255])
  await page.locator('#specks').check()
  await ready()
  assert.deepEqual(await parts(),[255,0,0])
  assert.ok((await text('speckCount')).includes('17 像素'))
  const maskParts=await download([[0,0],[65,40],[99,60],[55,15]],true)
  assert.deepEqual(maskParts.rgba,[0,255,255,0].map(v=>[v,v,v,255]))
  await click('[data-tool=guard]')
  await tap(65,40)
  assert.deepEqual(await parts(),[255,255,0])
  await click('#undo')
  await ready()
  assert.deepEqual(await parts(),[255,0,0])
  await page.locator('#specks').uncheck()
  await ready()
  assert.deepEqual(await parts(),[255,255,255])
  await click('#demo')
  await ready()
  await click('[data-view=matte]')
  await snap('matte')
  // The background stays white. The protected body first joins it at 18.
  async function checkDemoMatte(t, bodyGray) {
    assert.equal(await text('amount'), String(t), 'tolerance ' + t)
    const { w, h, rgba } = await download(locs.slice(0, 2), true)
    assert.equal(w, 800, 'tolerance ' + t + ': width')
    assert.equal(h, 600, 'tolerance ' + t + ': height')
    assert.deepEqual(
      rgba,
      [[255, 255, 255, 255], [bodyGray, bodyGray, bodyGray, 255]],
      'tolerance ' + t + ': rgba'
    )
  }
  await checkDemoMatte(26, 255)
  await click('#safe')
  await ready()
  await checkDemoMatte(17, 0)
  await slide('tolerance', 18)
  await checkDemoMatte(18, 255)
  await click('#demo')
  await ready()
  await click('[data-view=mask]')
  await page.setViewportSize({width:375,height:812})
  await snap('mobile')
  for (const width of [320,375,768,820,1024,1360]) {
    await page.setViewportSize({width,height:800})
    assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1),'overflow at '+width)
  }
  assert.deepEqual(errors,[])
  console.log('Offline editor passed: example, PNG pixels, history, import, multiple guards, add/subtract, brushes, protected edge repair, leak locator, crop, failed imports, matte PNG, temporary pan, keyboard controls, cleanup and responsive layout.')
} finally {
  if(errors.length)console.error(errors)
  await browser.close()
}
