import { readFile } from 'node:fs/promises'

const [built, downloadable] = await Promise.all([
  readFile('dist/index.html'),
  readFile('docs/index.html'),
])

if (!built.equals(downloadable)) {
  console.error(
    'docs/index.html is out of date. Copy the freshly built dist/index.html into docs/index.html.',
  )
  console.error('Built bytes: ' + built.length + ', downloadable bytes: ' + downloadable.length)
  process.exitCode = 1
} else {
  console.log('The downloadable offline editor matches the tested build.')
}
