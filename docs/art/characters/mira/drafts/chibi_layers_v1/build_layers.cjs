// Native PSD/PNG layer packaging. Artwork comes from the approved image and
// imagegen redraw plates; this script does not invent painted character details.
// Coordinates are in the approved 1254x1254 document. v1 is a separation study,
// NOT a finished Live2D rig: hidden hair/shoulder/cape areas still need redraw.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');
const { PNG } = require('pngjs');
const dir = __dirname;
const sourcePath = path.resolve(dir, '../chibi_live2d_v1/mira_chibi_compact_front_v2.png');
const sourceHash = () => crypto.createHash('sha256').update(fs.readFileSync(sourcePath)).digest('hex');
const hashBefore = sourceHash();
const src = PNG.sync.read(fs.readFileSync(sourcePath));
const blink = PNG.sync.read(fs.readFileSync(path.join(dir, 'aux_blink_closed.png')));
const skin = PNG.sync.read(fs.readFileSync(path.join(dir, 'aux_skin_foundation.png')));
const W = src.width, H = src.height, N = W * H;
assert.equal(W, 1254); assert.equal(H, 1254);
for (const p of [blink, skin]) { assert.equal(p.width, W); assert.equal(p.height, H); }
const image = () => new PNG({width: W, height: H});
const save = (name, p) => fs.writeFileSync(path.join(dir, name), PNG.sync.write(p));
function poly(points, x, y) {
  let inside = false;
  for (let i = 0, j = points.length - 1; i < points.length; j = i++) {
    const [a,b] = points[i], [c,d] = points[j];
    if ((b > y) !== (d > y) && x < (c-a)*(y-b)/(d-b)+a) inside = !inside;
  }
  return inside;
}
const rectangle = (a,b,c,d) => [[a,b],[c,b],[c,d],[a,d]];
const hairMaterial = (x,y,p) => src.data[p]>src.data[p+1] && src.data[p]>src.data[p+2]*1.12;
// Remove only neutral near-white connected to document borders, not enclosed
// eye whites or clothing highlights. Keep every retained original RGB byte.
const background = new Uint8Array(N), queue = new Int32Array(N);
let q0 = 0, q1 = 0;
function enqueue(i) {
  if (background[i]) return;
  const p = i * 4, r = src.data[p], g = src.data[p+1], b = src.data[p+2];
  if (Math.min(r,g,b) < 244 || Math.max(r,g,b)-Math.min(r,g,b) > 9) return;
  background[i] = 1; queue[q1++] = i;
}
for (let x=0;x<W;x++) { enqueue(x); enqueue((H-1)*W+x); }
for (let y=0;y<H;y++) { enqueue(y*W); enqueue(y*W+W-1); }
while (q0 < q1) {
  const i = queue[q0++], x = i % W, y = Math.floor(i/W);
  if(x) enqueue(i-1); if(x<W-1) enqueue(i+1);
  if(y) enqueue(i-W); if(y<H-1) enqueue(i+W);
}
const cutout = image();
for(let i=0;i<N;i++) if(!background[i]) {
  src.data.copy(cutout.data,i*4,i*4,i*4+4);
}
save('mira_cutout.png', cutout);

const eyePolys = [
  [[477,473],[499,445],[539,433],[574,441],[591,462],[591,491],[580,532],[554,541],[523,538],[497,530],[479,506]],
  [[665,462],[684,440],[716,433],[753,438],[784,460],[792,481],[785,512],[764,535],[724,543],[692,537],[674,519]]
];
const specs = [];
const part = (name, group, points, predicate = () => true) => {
  const s = {name,group,points,predicate,img:image(),visible:true}; specs.push(s); return s;
};
const iris = (cx,cy) => (x,y) => ((x-cx)/35)**2 + ((y-cy)/43)**2 <= 1;
// Original eye footprint is retained as a patch including its painted skin rim.
// Iris and dark eyelash pixels are separate, but their occluded extensions are
// deliberately not fabricated: this is suitable for inspection, not gaze rigging.
for (let e=0;e<2;e++) {
  const side = e ? 'ViewerRight' : 'ViewerLeft';
  part('Eye_'+side+'_Lashes', 'EyesOpen', eyePolys[e], (x,y,p) =>
    src.data[p]<160 && src.data[p+1]<112 && y < 501 && !iris(e?710:550,495)(x,y));
  part('Eye_'+side+'_IrisVisible', 'EyesOpen', eyePolys[e], iris(e?710:550,495));
  part('Eye_'+side+'_WhiteSkinRim', 'EyesOpen', eyePolys[e]);
}
part('Hat_Charm', 'Hat', rectangle(987,242,1074,419));
part('Face_Mouth', 'Face', rectangle(597,550,662,575));
part('Face_Nose', 'Face', rectangle(614,513,642,544));
part('Face_Brow_ViewerLeft', 'Face', rectangle(512,383,593,412));
part('Face_Brow_ViewerRight', 'Face', rectangle(679,382,758,412));
part('Costume_CollarNeck', 'Costume', [[560,615],[593,614],[617,619],[645,619],[677,612],[695,616],[697,649],[655,672],[610,672],[555,650]]);
part('Costume_ChestCharm', 'Costume', [[594,650],[658,650],[657,692],[651,725],[628,753],[603,726],[597,692]]);
part('Costume_Satchel', 'Costume', [[689,810],[744,810],[781,896],[737,908],[687,883],[675,842]]);
part('Costume_Hand_ViewerLeft', 'Costume', [[307,838],[355,828],[393,855],[389,886],[370,915],[308,920]]);
part('Costume_Hand_ViewerRight', 'Costume', [[870,830],[934,842],[945,918],[884,920],[846,887],[851,853]]);
part('Costume_Arm_ViewerLeft', 'Costume', [[481,732],[531,744],[508,789],[465,818],[428,866],[395,887],[350,841],[374,782],[423,756]]);
part('Costume_Arm_ViewerRight', 'Costume', [[723,740],[773,730],[827,757],[882,785],[903,840],[861,887],[831,864],[792,815],[748,785]]);
part('Costume_Cape_ViewerLeft', 'Costume', [[626,622],[626,677],[592,699],[533,726],[481,742],[441,756],[396,773],[379,730],[455,669],[523,631]]);
part('Costume_Cape_ViewerRight', 'Costume', [[625,622],[625,678],[658,700],[717,727],[778,744],[828,760],[859,778],[872,730],[795,667],[723,631]]);
part('Hat_MainVisible', 'Hat', [[0,0],[1254,0],[1254,620],[884,620],[879,579],[900,539],[879,489],[852,450],[833,403],[797,352],[759,329],[678,291],[610,280],[537,284],[456,292],[408,325],[373,369],[342,409],[309,438],[277,499],[187,493],[0,448]], (x,y,p)=>{
  const intrusion = poly([[400,328],[446,306],[414,350],[371,398],[341,425],[313,454],[318,430],[357,382]],x,y)
    || poly([[798,356],[813,368],[836,406],[853,451],[879,493],[885,533],[872,553],[860,504],[837,464],[820,418]],x,y);
  return !(intrusion && src.data[p]>175 && src.data[p+1]>110 && src.data[p+2]>85);
});
part('Face_BaseVisible', 'Face', [[526,348],[553,347],[579,385],[604,445],[642,479],[675,499],[707,448],[727,370],[757,398],[783,450],[797,497],[776,554],[742,589],[696,610],[637,617],[579,608],[531,588],[497,555],[478,507],[486,449],[504,396]]);
part('Hair_FrontLock_ViewerLeft', 'Hair', [[480,433],[492,482],[494,547],[511,586],[521,638],[497,689],[445,690],[399,676],[382,610],[390,551],[403,509],[435,461]],hairMaterial);
part('Hair_FrontLock_ViewerRight', 'Hair', [[778,438],[804,463],[846,507],[865,556],[867,609],[855,672],[810,690],[760,690],[736,638],[745,585],[769,550],[782,494]],hairMaterial);
part('Hair_MainVisible', 'Hair', rectangle(0,280,1254,698));
part('Costume_LegBoot_ViewerLeft', 'Costume', rectangle(495,990,623,1254));
part('Costume_LegBoot_ViewerRight', 'Costume', rectangle(634,990,766,1254));
part('Costume_TorsoBelts', 'Costume', [[527,708],[728,708],[726,818],[692,861],[592,848],[540,829],[507,795]]);
part('Costume_SkirtRuffle', 'Costume', [[562,808],[642,827],[700,841],[744,890],[781,909],[823,906],[863,979],[822,1023],[721,1036],[614,1033],[495,1032],[437,1019],[394,985],[379,951],[436,894],[494,839]]);
part('Costume_RearCape_ViewerLeft', 'Costume', rectangle(0,698,627,1254));
part('Costume_RearCape_ViewerRight', 'Costume', rectangle(627,698,1254,1254));
const owner = new Int16Array(N).fill(-1);
// Foreground cheek locks must be classified before the cape behind them.
const priority = specs.map((s,i)=>i);
for (const name of ['Hair_FrontLock_ViewerRight','Hair_FrontLock_ViewerLeft']) {
  const i=specs.findIndex(s=>s.name===name);priority.splice(priority.indexOf(i),1);
  priority.splice(priority.indexOf(specs.findIndex(s=>s.name==='Costume_ChestCharm')),0,i);
}
const faceIndex=specs.findIndex(s=>s.name==='Face_BaseVisible');
priority.splice(priority.indexOf(faceIndex),1);
priority.splice(priority.indexOf(specs.findIndex(s=>s.name==='Hair_FrontLock_ViewerLeft')),0,faceIndex);
for(let y=0;y<H;y++) for(let x=0;x<W;x++) {
  const i=y*W+x,p=i*4; if(!cutout.data[p+3]) continue;
  const s=priority.find(i=>poly(specs[i].points,x+.5,y+.5)&&specs[i].predicate(x,y,p));
  assert(s>=0, 'Unassigned retained pixel '+x+','+y); owner[i]=s;
  cutout.data.copy(specs[s].img.data,p,p,p+4);
}
// Eye material plates use only local polygons, never the regenerated full body.
// Original eye patches cover these foundations in the default open state.
const foundations=[], closed=[];
for(let e=0;e<2;e++) {
  const side=e?'ViewerRight':'ViewerLeft';
  const base={name:'Face_EyeFoundation_'+side,group:'Face',img:image(),visible:true};
  const lid={name:'Eye_'+side+'_ClosedPatch',group:'EyesClosed',img:image(),visible:false};
  for(let y=420;y<550;y++) for(let x=460;x<805;x++) {
    if(!poly(eyePolys[e],x+.5,y+.5)) continue;
    const p=(y*W+x)*4;
    skin.data.copy(base.img.data,p,p,p+4);
    blink.data.copy(lid.img.data,p,p,p+4);
  }
  foundations.push(base); closed.push(lid);
}
// PSD list and manifest are top-to-bottom. Regions are a lossless partition;
// foundations belong below Face so they never alter unaffected original pixels.
const groups = [
  {name:'EyesClosed',visible:false,layers:closed},
  ...['EyesOpen','Hat','Hair','Face','Costume'].map(name=>({name,visible:true,layers:[...specs.filter(s=>s.group===name),...(name==='Face'?foundations:[])]}))
];
const layers = groups.flatMap(g=>g.layers);
function composite(enabled) {
  const out=image();
  for(const l of [...layers].reverse()) if(enabled(l)) {
    for(let p=0;p<out.data.length;p+=4) if(l.img.data[p+3]) l.img.data.copy(out.data,p,p,p+4);
  }
  return out;
}
const open=composite(l=>l.visible), shut=composite(l=>l.group!=='EyesOpen');
assert.deepEqual(open.data,cutout.data,'Neutral assembly must equal the approved cutout');
save('preview_open.png',open); save('preview_closed.png',shut);
let changed=0;
for(let i=0;i<N;i++) if(!open.data.subarray(i*4,i*4+4).equals(shut.data.subarray(i*4,i*4+4))) {
  changed++; assert(eyePolys.some(s=>poly(s,i%W+.5,Math.floor(i/W)+.5)));
}
fs.mkdirSync(path.join(dir,'parts'),{recursive:true});
const manifest={width:W,height:H,groups:[], sourceSha256:hashBefore};
function crop(img) {
  let x0=W,y0=H,x1=0,y1=0,pixels=0;
  for(let y=0;y<H;y++)for(let x=0;x<W;x++)if(img.data[(y*W+x)*4+3]){
    x0=Math.min(x0,x);y0=Math.min(y0,y);x1=Math.max(x1,x+1);y1=Math.max(y1,y+1);pixels++;
  }
  assert(pixels>0); const w=x1-x0,h=y1-y0, data=Buffer.alloc(w*h*4);
  for(let y=0;y<h;y++)img.data.copy(data,y*w*4,((y+y0)*W+x0)*4,((y+y0)*W+x1)*4);
  return {x:x0,y:y0,w,h,data,pixels};
}
for(const g of groups) {
  const m={name:g.name,visible:g.visible,layers:[]};manifest.groups.push(m);
  for(const l of g.layers){
    const c=crop(l.img);l.crop=c;
    const p=new PNG({width:c.w,height:c.h});c.data.copy(p.data);
    fs.writeFileSync(path.join(dir,'parts',l.name+'.png'),PNG.sync.write(p));
    m.layers.push({name:l.name,file:'parts/'+l.name+'.png',x:c.x,y:c.y,width:c.w,height:c.h,visible:l.visible,pixels:c.pixels});
  }
}
fs.writeFileSync(path.join(dir,'layers.json'),JSON.stringify(manifest,null,2)+'\n');

// Small native PSD writer: uncompressed RGB8 pixel layers, normal blend, unique
// layer IDs, section dividers and merged RGBA. Adobe format specification:
// https://www.adobe.com/devnet-apps/photoshop/fileformatashtml/
const cat=(...b)=>Buffer.concat(b);
const u16=n=>{const b=Buffer.alloc(2);b.writeUInt16BE(n);return b;};
const i16=n=>{const b=Buffer.alloc(2);b.writeInt16BE(n);return b;};
const u32=n=>{const b=Buffer.alloc(4);b.writeUInt32BE(n);return b;};
const i32=n=>{const b=Buffer.alloc(4);b.writeInt32BE(n);return b;};
const ascii=s=>Buffer.from(s,'ascii');
const block=(key,data)=>cat(ascii('8BIM'+key),u32(data.length),data,data.length%2?Buffer.alloc(1):Buffer.alloc(0));
const unicode=s=>{const b=Buffer.from(s,'utf16le');b.swap16();return cat(u32(s.length),b);};
const pascal=s=>{const b=Buffer.from(s,'ascii').subarray(0,255),n=b.length+1;return cat(Buffer.from([b.length]),b,Buffer.alloc((4-n%4)%4));};
const records=[],channelData=[];let id=1;
function record(name,visible,c,type) {
  const channels=c?[-1,0,1,2]:[];
  const extra=cat(u32(0),u32(0),pascal(name),block('luni',unicode(name)),block('lyid',u32(id++)),
    type?block('lsct',cat(u32(type),ascii('8BIMnorm'))):Buffer.alloc(0));
  records.push(cat(i32(c?c.y:0),i32(c?c.x:0),i32(c?c.y+c.h:0),i32(c?c.x+c.w:0),u16(channels.length),
    ...channels.map(n=>cat(i16(n),u32(c.w*c.h+2))),ascii('8BIMnorm'),Buffer.from([255,0,visible?0:2,0]),u32(extra.length),extra));
  for(const channel of channels){const b=Buffer.alloc(c.w*c.h);for(let i=0;i<b.length;i++)b[i]=c.data[i*4+(channel<0?3:channel)];channelData.push(cat(u16(0),b));}
}
for(const g of [...groups].reverse()){
  record('</Layer group>',true,null,3);
  for(const l of [...g.layers].reverse())record(l.name,l.visible,l.crop,0);
  record(g.name,g.visible,null,1);
}
let info=cat(i16(-records.length),...records,...channelData);
if(info.length%2)info=cat(info,Buffer.alloc(1));
const layerMask=cat(u32(info.length),info,u32(0));
const merged=[];for(let c=0;c<4;c++){const b=Buffer.alloc(N);for(let i=0;i<N;i++)b[i]=open.data[i*4+c];merged.push(b);}
const header=cat(ascii('8BPS'),u16(1),Buffer.alloc(6),u16(4),u32(H),u32(W),u16(8),u16(3));
fs.writeFileSync(path.join(dir,'mira_chibi_layers_v1.psd'),cat(header,u32(0),u32(0),u32(layerMask.length),layerMask,u16(0),...merged));
assert.equal(sourceHash(),hashBefore,'Approved source changed');
const report={sourceSha256:hashBefore,sourceUnchanged:true,width:W,height:H,groups:groups.length,pixelLayers:layers.length,
  retainedOriginalPixels:owner.reduce((n,o)=>n+(o>=0),0),removedBorderBackgroundPixels:q1,
  neutralAssemblyExact:true,blinkChangedPixels:changed,blinkChangesRestrictedToEyePolygons:true,
  psd:'RGB8, normal blend, cropped RGBA layers, groups, merged alpha',
  limitations:['First-pass contour masks still need manual refinement at hair/hat/collar overlaps.',
    'Border-connected white background removed; anti-aliased white fringe still needs edge cleanup.',
    'Visible-only silhouette cuts: not fully reconstructed hidden anatomy/hair/clothing.',
    'Iris visible portions only; not ready for translating gaze.',
    'Generated closed-eye/skin patches require manual visual acceptance.',
    'No Cubism import or rig has been verified.']};
fs.writeFileSync(path.join(dir,'validation.json'),JSON.stringify(report,null,2)+'\n');
console.log(JSON.stringify(report,null,2));
