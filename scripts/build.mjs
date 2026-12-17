import {build} from 'esbuild'
import {execFileSync} from 'node:child_process'
import {copyFile, mkdir, readFile, writeFile} from 'node:fs/promises'
import {fileURLToPath} from 'node:url'

process.chdir(fileURLToPath(new URL('..',import.meta.url)))
execFileSync('moon',['build','--target','js','--release'],{stdio:'inherit'})
await copyFile('_build/js/release/build/cmd/bridge/bridge.js','web/moon.js')
const bundle=async options=>(await build({
  format:'iife',bundle:true,write:false,minify:true,platform:'browser',target:'es2022',
  ...options
})).outputFiles[0].text

// Package the worker too so the editor works locally under file:// without a server.
const worker = await bundle({entryPoints:['web/worker.js']})
const [html,styles,app]=await Promise.all(['index.html','style.css','app.js']
  .map(file=>readFile('web/'+file,'utf8')))
const start=/new Worker\(new URL\(['"]\.\/worker\.js['"],\s*import\.meta\.url\),\s*\{type:\s*['"]module['"]\}\)/
if (!start.test(app)) throw Error('Update inline worker build for web/app.js')
const source='const workerURL=URL.createObjectURL(new Blob(['+JSON.stringify(worker)+'],{type:"text/javascript"}));\n'+
  app.replace(start,'new Worker(workerURL)')
const script=await bundle({stdin:{contents:source,resolveDir:fileURLToPath(new URL('../web/',import.meta.url)),sourcefile:'app.js'}})
const license=await readFile('LICENSE','utf8')
const output=html.replace('<head>',()=>'<head>\n<!--\n'+license+'-->')
  .replace('<link rel="stylesheet" href="style.css">',()=>'<style>'+styles+'</style>')
  .replace('<script type="module" src="app.js"></script>',()=>'<script>'+script+'</script>')
if (/src="app.js"|href="style.css"/.test(output)||!output.includes(script)||!output.includes(styles))
  throw Error('Could not inline editor assets')
await mkdir('dist',{recursive:true})
await writeFile('dist/index.html',output)
console.log('Created dist/index.html ('+Buffer.byteLength(output)+' bytes)')
