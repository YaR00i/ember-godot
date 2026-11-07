const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {PNG}=require('pngjs');
const ag=require(process.env.MIRA_PSD_CHECK_MODULE);
ag.initializeCanvas(()=>{throw Error('Canvas not required for raw image data')},
  (width,height)=>({width,height,data:new Uint8ClampedArray(width*height*4)}));
const dir=__dirname,read=name=>PNG.sync.read(fs.readFileSync(path.join(dir,name)));
const manifest=JSON.parse(fs.readFileSync(path.join(dir,'layers.json'),'utf8'));
const psd=ag.readPsd(fs.readFileSync(path.join(dir,'mira_chibi_layers_v2.psd')),
  {useImageData:true,skipThumbnail:true,throwForMissingFeatures:true});
assert.equal(psd.width,manifest.width);assert.equal(psd.height,manifest.height);
assert.equal(psd.children.length,manifest.groups.length);
for(const g of manifest.groups){
  const pg=psd.children.find(x=>x.name===g.name);
  assert(pg);assert.equal(!!pg.hidden,!g.visible);assert.equal(pg.children.length,g.layers.length);
  for(const l of g.layers){
    const pl=pg.children.find(x=>x.name===l.name);assert(pl);
    assert.equal(pl.left,l.x);assert.equal(pl.top,l.y);assert.equal(!!pl.hidden,!l.visible);
    assert.deepEqual(Buffer.from(pl.imageData.data),read(l.file).data);
  }
}
const open=read('preview_open.png');
assert.deepEqual(Buffer.from(psd.imageData.data),open.data,'PSD merged RGBA');
function samePixels(a,b){
  const p=read(a),q=read(b);assert.equal(p.width,q.width);assert.equal(p.height,q.height);
  for(let i=0;i<p.data.length;i+=4){
    assert.equal(p.data[i+3],q.data[i+3],a+' alpha');
    if(p.data[i+3])assert.deepEqual(p.data.subarray(i,i+3),q.data.subarray(i,i+3),a+' RGB');
  }
}
samePixels('preview_open.png','aseprite_constructed_open.png');
samePixels('preview_open.png','aseprite_reopen_open.png');
samePixels('preview_closed.png','aseprite_preview_closed.png');
const approvedClosed=PNG.sync.read(fs.readFileSync(path.resolve(dir,'../chibi_layers_v1/preview_closed.png')));
assert.deepEqual(read('preview_closed.png').data,approvedClosed.data,'Accepted closed-eye image must be preserved exactly');
const report=JSON.parse(fs.readFileSync(path.join(dir,'validation.json'),'utf8'));
Object.assign(report,{psdIndependentParser:'ag-psd '+require(path.join(process.env.MIRA_PSD_CHECK_MODULE,'package.json')).version,
  psdLayersAndMergedPixelsExact:true,asepriteNativeConstructionExact:true,
  asepriteSaveReopenExact:true,asepriteBlinkToggleExact:true,
  asepriteDirectPsdImport:false,cubismImportVerified:false});
fs.writeFileSync(path.join(dir,'validation.json'),JSON.stringify(report,null,2)+'\n');
console.log(JSON.stringify(report,null,2));
