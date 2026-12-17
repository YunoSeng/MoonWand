import { analyze } from './moon.js'

let rgba, width, height
self.onmessage = ({data}) => {
  if (data.rgba) {
    ;({rgba, width, height}=data)
    return
  }
  const {id,seed,protect,tolerance}=data
  try {
    const result=analyze(rgba,width,height,seed,protect,tolerance)
    const [safe,hit,len]=result
    if(len<0 || result.length!==3+len+width*height) throw Error('选区数据无效')
    const dataView=Array.isArray(result)?Int32Array.from(result):result
    const path=new Int32Array(dataView.subarray(3,3+len))
    const mask=new Uint8Array(dataView.subarray(3+len))
    postMessage({id,safe,hit,path,mask},[path.buffer,mask.buffer])
  } catch(error) {
    postMessage({id,error:String(error.message || error)})
  }
}
