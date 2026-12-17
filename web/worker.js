import { analyzeForEditor, finishMask, leakPixel } from './moon.js'

let rgba, width, height
self.onmessage = ({data}) => {
  if (data.rgba) {
    ;({rgba, width, height}=data)
    return
  }
  if(data.edgeId!==undefined){
    const {edgeId,mask,offset,feather}=data
    try {
      const advice=new Int32Array(5)
      const result=finishMask(rgba,mask,width,height,data.protect,offset,feather,data.maxArea,advice)
      if(result.length!==width*height)throw Error('边缘数据无效')
      postMessage({edgeId,result,advice},[result.buffer])
    } catch(error) {
      postMessage({edgeId,error:String(error.message||error)})
    }
    return
  }
  const {id,seed,protect,tolerance}=data
  try {
    const {safe,hit,path,mask}=analyzeForEditor(rgba,width,height,seed,protect,tolerance)
    if(mask.length!==width*height)throw Error('选区数据无效')
    const peak=leakPixel(rgba,path)
    postMessage({id,safe,hit,peak,path,mask},[path.buffer,mask.buffer])
  } catch(error) {
    postMessage({id,error:String(error.message || error)})
  }
}
