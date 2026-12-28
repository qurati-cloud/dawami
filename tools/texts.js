// collects every fixed text of the app into texts.js, so the admin can change it. Run: node tools/texts.js
const fs=require('fs'),s=fs.readFileSync('app.js','utf8')+fs.readFileSync('base.js','utf8').match(/const ERR=.*/)[0];
const src=s.replace(/cnt\([^()]*(\([^()]*\)[^()]*)*\)/g,'');
const AR=/[\u0621-\u064a]/,out=new Set(),add=t=>{t=t.trim().replace(/\\n/g,'');if(AR.test(t)&&t.length>1&&!/[{}\\`]|=>/.test(t))out.add(t)};
for(const m of src.matchAll(/>([^<>`$'"=;]+)</g))add(m[1]);
for(const m of src.matchAll(/(?<=[(:?,=\[] ?)'([^'\n<>$]+)'/g))m[1]===m[1].trim()&&!/^[،:·]|[:(]$/.test(m[1])&&add(m[1]);
for(const m of src.matchAll(/placeholder="([^"$]+)"/g))add(m[1]);
fs.writeFileSync('texts.js','window.DW_TEXTS='+JSON.stringify([...out],null,0).replace(/","/g,'",\n"')+';\n');console.log(out.size);
