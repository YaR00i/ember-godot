// Local alpha correction of enclosed background pockets in existing native art.
// No resampling, colour changes, restyling or new painted character details.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),crypto=require('node:crypto');
const {PNG}=require('pngjs');
const dir=__dirname,source=path.resolve(dir,'../chibi_layers_v2');
const read=f=>PNG.sync.read(fs.readFileSync(path.join(source,f)));
const original=read('mira_cutout.png'),W=original.width,H=original.height,N=W*H;
const mask=new Uint8Array(N),queue=new Int32Array(N);
// Confirmed white enclosed gaps between the viewer-left hair curls, not highlights.
const seeds=[[323,475],[348,540],[366,517],[383,602]];
const regions=[];
for(const [sx,sy] of seeds) {
  let a=0,b=0,x0=W,y0=H,x1=0,y1=0;
  function add(i){
    if(i<0||mask[i])return;
    const x=i%W,y=Math.floor(i/W),p=i*4,r=original.data[p],g=original.data[p+1],blue=original.data[p+2];
    // Bounded hair-only repair. Eye whites, forehead and cream blouse excluded.
    if(x<290||x>415||y<440||y>625||!original.data[p+3]||Math.min(r,g,blue)<232||Math.max(r,g,blue)-Math.min(r,g,blue)>14)return;
    mask[i]=1;queue[b++]=i;x0=Math.min(x0,x);y0=Math.min(y0,y);x1=Math.max(x1,x);y1=Math.max(y1,y);
  }
  add(sy*W+sx);assert(b>0,'Seed must hit a confirmed neutral white background gap');
  while(a<b){const i=queue[a++],x=i%W,y=Math.floor(i/W);
    if(x)add(i-1);if(x<W-1)add(i+1);if(y)add(i-W);if(y<H-1)add(i+W);
  }
  regions.push({seed:[sx,sy],pixels:b,bounds:[x0,y0,x1,y1]});
}
const preview=new PNG({width:W,height:H});original.data.copy(preview.data);
const maskPNG=new PNG({width:W,height:H});
let pixels=0;
for(let i=0;i<N;i++)if(mask[i]){preview.data[i*4+3]=0;maskPNG.data.set([255,0,255,255],i*4);pixels++;}
fs.writeFileSync(path.join(dir,'preview_open.png'),PNG.sync.write(preview));
fs.writeFileSync(path.join(dir,'removed_background_mask.png'),PNG.sync.write(maskPNG));
fs.mkdirSync(path.join(dir,'parts'),{recursive:true});
const manifest=JSON.parse(fs.readFileSync(path.join(source,'layers.json'),'utf8'));
let removedLayerPixels=0;
for(const g of manifest.groups)for(const l of g.layers){
  const img=read(l.file),before=Buffer.from(img.data);let retained=0;
  for(let y=0;y<img.height;y++)for(let x=0;x<img.width;x++){
    const p=(y*img.width+x)*4,i=(y+l.y)*W+x+l.x;
    if(mask[i]&&img.data[p+3]){img.data[p+3]=0;removedLayerPixels++;}
    if(img.data[p+3])retained++;
    assert.deepEqual(img.data.subarray(p,p+3),before.subarray(p,p+3),'RGB must remain unchanged');
    if(!mask[i])assert.equal(img.data[p+3],before[p+3],'Alpha outside repair must remain unchanged');
  }
  assert(retained>0);l.pixels=retained;
  fs.writeFileSync(path.join(dir,l.file),PNG.sync.write(img));
}
fs.writeFileSync(path.join(dir,'layers.json'),JSON.stringify(manifest,null,2)+'\n');
const previousAnimation=path.resolve(dir,'../chibi_idle_v1/mira_chibi_idle_v1.aseprite');
const repair={regions,removedBackgroundPixels:pixels,removedLayerPixels,onlyAlphaChanged:true,
  previousAnimationSha256:crypto.createHash('sha256').update(fs.readFileSync(previousAnimation)).digest('hex')};
fs.writeFileSync(path.join(dir,'repair.json'),JSON.stringify(repair,null,2)+'\n');
console.log(JSON.stringify(repair,null,2));
