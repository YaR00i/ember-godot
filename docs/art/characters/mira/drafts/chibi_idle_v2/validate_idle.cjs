const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),crypto=require('node:crypto');
const {PNG}=require('pngjs'),sharp=require('sharp');
const dir=__dirname,source=dir;
const read=(base,name)=>PNG.sync.read(fs.readFileSync(path.join(base,name)));
const manifest=JSON.parse(fs.readFileSync(path.join(source,'layers.json'),'utf8'));
const motion=JSON.parse(fs.readFileSync(path.join(dir,'motion.json'),'utf8'));
const W=motion.width,H=motion.height;
assert.equal(motion.frames.length,50);
assert.equal(motion.frames.filter(f=>f.closed).length,2);
const parts=manifest.groups.flatMap(g=>g.layers.map(l=>({...l,img:read(source,l.file)})));
function compose(state){
  const out=new PNG({width:W,height:H}),tracks=new Map(state.parts.map(t=>[t.name,t]));
  for(const l of [...parts].reverse()) {
    const t=tracks.get(l.name);if(!t.visible)continue;
    for(let y=0;y<l.height;y++)for(let x=0;x<l.width;x++) {
      const p=(y*l.width+x)*4,xx=x+l.x+t.dx,yy=y+l.y+t.dy;
      if(l.img.data[p+3]&&xx>=0&&xx<W&&yy>=0&&yy<H)l.img.data.copy(out.data,(yy*W+xx)*4,p,p+4);
    }
  }return out;
}
function compare(a,b,label){
  assert.equal(a.width,b.width);assert.equal(a.height,b.height);
  for(let p=0;p<a.data.length;p+=4){
    assert.equal(a.data[p+3],b.data[p+3],label+' alpha');
    if(a.data[p+3])assert.deepEqual(a.data.subarray(p,p+3),b.data.subarray(p,p+3),label+' RGB');
  }
}
for(const f of [1,13,27,28,50]) {
  const name=String(f).padStart(2,'0'),png=read(dir,'key_'+name+'.png');
  compare(compose(motion.frames[f-1]),png,'manifest frame '+f);
  compare(png,read(dir,'reopen_key_'+name+'.png'),'reopen frame '+f);
}
compare(read(dir,'key_01.png'),read(source,'preview_open.png'),'neutral approved image');
compare(read(dir,'key_50.png'),read(dir,'key_01.png'),'loop endpoints');
async function finish(){
  const meta=await sharp(path.join(dir,'mira_chibi_idle_v2.gif'),{animated:true}).metadata();
  assert.equal(meta.pages,50);assert.equal(meta.width,W);assert.equal(meta.pageHeight,H);
  assert(meta.delay.every(ms=>ms===80));assert.equal(meta.loop,0);
  assert(meta.hasAlpha,'GIF must preserve transparent background');
  const sourceFile=path.resolve(dir,'../chibi_idle_v1/mira_chibi_idle_v1.aseprite');
  const repair=JSON.parse(fs.readFileSync(path.join(dir,'repair.json'),'utf8'));
  assert.equal(crypto.createHash('sha256').update(fs.readFileSync(sourceFile)).digest('hex'),repair.previousAnimationSha256,'Previous animation must remain unchanged');
  const priorMotion=JSON.parse(fs.readFileSync(path.resolve(dir,'../chibi_idle_v1/motion.json'),'utf8'));
  assert.deepEqual(motion,priorMotion,'Animation timing and positions must stay unchanged');
  const gifFirst=await sharp(path.join(dir,'mira_chibi_idle_v2.gif')).ensureAlpha().raw().toBuffer();
  for(const r of repair.regions){const [x,y]=r.seed;assert.equal(gifFirst[(y*W+x)*4+3],0,'Repaired gap must be transparent in GIF');}
  const report={frames:50,durationMs:4000,frameDurationMs:80,loop:true,
    closedFrames:[27,28],blinkDurationMs:160,sourceGroups:6,sourcePixelLayers:36,
    keyframesMatchSourceLayerComposition:true,saveReopenKeyframesExact:true,
    neutralFrameMatchesAlphaCorrectedCutout:true,loopEndpointsExact:true,gifDimensions:[W,H],
    repair,previousAnimationUnchanged:true,motionAndTimingUnchanged:true,gifRepairSeedsTransparent:true,
    previousAsepriteSha256:crypto.createHash('sha256').update(fs.readFileSync(sourceFile)).digest('hex'),
    motion:'integer cel translations, head 0..-4px, torso 0..-2px, front locks +/-1px; no rotation or deformation',
    limitations:['Aseprite paper-cut animation study, NOT Cubism rig.','Blink swaps two accepted poses; no intermediate lid deformation.',
      'GIF palette quantization; original source pixels remain in editable Aseprite.',
      'Enclosed viewer-left hair background gaps repaired locally; outer white fringe and fine-strand ownership remain separate issues.']};
  fs.writeFileSync(path.join(dir,'validation.json'),JSON.stringify(report,null,2)+'\n');
  console.log(JSON.stringify(report,null,2));
}
finish().catch(e=>{console.error(e);process.exitCode=1;});
