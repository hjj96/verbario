const fs = require('fs');
const t = fs.readFileSync(__dirname + '/src/template.html', 'utf8');
const inl = (f) => fs.readFileSync(__dirname + '/src/' + f, 'utf8').replace(/<\/script/gi, '<\\/script');
const out = t.replace('/*CORE*/', () => inl('core.js')).replace('/*LEVELS*/', () => inl('levels.js')).replace('/*UI*/', () => inl('ui.js'));
fs.mkdirSync(__dirname + '/dist', { recursive: true });
fs.writeFileSync(__dirname + '/dist/niti.html', out);
console.log('built', out.length, 'bytes');
