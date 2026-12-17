// Original example artwork. The left rim has one deliberately pale segment.
export function sticker(){
  const canvas=document.createElement('canvas')
  canvas.width=800
  canvas.height=600
  const c=canvas.getContext('2d')
  const ink='#273057', violet='#9684e8', gold='#ffc65c', ice='#fefbf5'
  c.lineJoin='round'
  c.lineCap='round'
  function shape(path,fill,stroke=ink,width=9){
    if(fill){c.fillStyle=fill;c.fill(path)}
    if(stroke){c.strokeStyle=stroke;c.lineWidth=width;c.stroke(path)}
  }
  function rect(x,y,w,h,r,...style){
    const p=new Path2D()
    p.roundRect(x,y,w,h,r)
    shape(p,...style)
  }
  function oval(x,y,rx,ry,...style){
    const p=new Path2D()
    p.ellipse(x,y,rx,ry,0,0,Math.PI*2)
    shape(p,...style)
  }
  function path(d,...style){shape(new Path2D(d),...style)}
  function star(x,y,s){
    c.save()
    c.translate(x,y)
    c.scale(s,s)
    path('M0 -32 Q5 -3 26 0 Q5 4 0 32 Q-4 4 -26 0 Q-4 -3 0 -32Z',gold,ink,6)
    c.restore()
  }
  rect(0,0,800,600,0,'white',null)
  star(158,156,1.02)
  star(636,401,1.1)
  star(590,126,.58)
  oval(655,210,10,10,'#f88f83',ink,5)
  oval(115,409,8,8,violet,ink,5)
  path('M351 199 L330 122 L348 116 L379 193Z',ink)
  oval(337,106,32,32,gold)
  oval(328,96,9,8,ice,null)
  rect(514,258,90,105,34,violet)
  rect(313,403,80,89,25,violet)
  rect(431,397,72,94,25,violet)
  rect(297,468,97,40,20,ink)
  rect(426,468,98,40,20,ink)
  path('M316 381 Q260 419 210 386 L188 424 Q269 483 347 421Z',violet)
  oval(194,398,36,32,gold)
  path('M490 375 Q568 394 589 327 L626 344 Q606 438 504 422Z',violet)
  oval(610,326,33,36,gold)
  rect(230,163,326,284,95,ice)
  path('M248 390 Q279 442 337 442 H448 Q536 443 550 363 Q520 414 446 416 H341 Q277 417 248 390Z','#d5cfff',null)
  rect(267,204,262,145,64,ink)
  path('M281 264 Q285 213 352 214 H411 Q319 242 285 289Z','#485080',null)
  oval(342,270,14,25,'#95ece4',null)
  oval(452,270,14,25,'#95ece4',null)
  path('M376 288 Q397 309 418 288',null,'#95ece4',8)
  oval(312,300,15,7,'#fb978d',null)
  oval(484,300,15,7,'#fb978d',null)
  rect(452,375,52,14,7,violet,ink,4)
  oval(468,382,5,5,ice,null)
  c.fillStyle='#d2d2d2'
  c.fillRect(224,305,12,17)
  return canvas
}

export function icons(){
  const paths={
    help:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0 M9 9a3 3 0 1 1 4 2.8q-1 .4-1 2 M12 17v.1',
    open:'M3 20V5h7l2 3h8v4M3 20l3-8h16l-3 8Z',
    download:'M12 3v12m-5-5 5 5 5-5M4 15v5h16v-5',
    wand:'M3 18 14 7l3 3L6 21zM10 11l3 3 M6 3v5M3.5 5.5h5M19 2v4m-2-2h4M18.5 14v6M15.5 17h6',
    shield:'M12 2 3.5 6v6q0 6 8.5 10 8.5-4 8.5-10V6z M8 12l3 3 5-6',
    brush:'M9 14Q7 11 4 15Q3 19 2 20Q9 23 10 16zM8 13 18 3q3-2 3 2L10 16',
    restore:'M6 20 2 16 14 3q1-1 2 0l5 5q1 1 0 2L11 20H6m1-10 8 6m-5 4h12',
    hand:'M5 13V6a2 2 0 0 1 4 0v5-7a2 2 0 0 1 4 0v7-5a2 2 0 0 1 4 0v6-3a2 2 0 0 1 4 0v6q0 7-8 7h-1q-5 0-10-9 0-4 3 0z',
    undo:'M10 5 4 11l6 6M4 11h10q6 0 6 8',
    redo:'M14 5l6 6-6 6m6-6H10q-6 0-6 8',
    minus:'M5 12h14',plus:'M5 12h14m-7-7v14',fit:'M3 9V4h5m8 0h5v5M3 15v5h5m8 0h5v-5',
    invert:'M12 2a10 10 0 1 0 .01 0 M12 2v20M6 7h5M4 12h7M6 17h5',
    clear:'M4 6h16M6 6l1 15h10l1-15M9 6V3h6v3m-5 4v7m4-7v7',
    close:'M5 5l14 14M19 5 5 19'
  }
  for(const button of document.querySelectorAll('[data-icon]')){
    button.insertAdjacentHTML('afterbegin','<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round" aria-hidden="true"><path d="'+paths[button.dataset.icon]+'"/></svg>')
  }
}
