const http = require('http');
const fs = require('fs');
const path = require('path');
const MIME = {
  '.html': 'text/html', '.css': 'text/css', '.js': 'application/javascript',
  '.svg': 'image/svg+xml', '.png': 'image/png', '.md': 'text/plain',
  '.sh': 'text/plain'
};
http.createServer((req, res) => {
  const urlPath = new URL(req.url, 'http://localhost').pathname;
  let filePath = path.join(__dirname, urlPath === '/' ? 'index.html' : urlPath);
  fs.readFile(filePath, (err, data) => {
    if (err) { res.writeHead(404); res.end('Not found'); return; }
    res.writeHead(200, { 'Content-Type': MIME[path.extname(filePath)] || 'application/octet-stream' });
    res.end(data);
  });
}).listen(5001, () => console.log('Preview on port 5001'));
