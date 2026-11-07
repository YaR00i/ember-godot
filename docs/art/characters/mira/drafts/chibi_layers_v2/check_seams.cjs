// Diagnostic rigid shifts only. This is not Live2D deformation/rig validation.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {PNG}=require('pngjs');
const dir=__dirname,read=(base,f)=>PNG.sync.read(fs.readFileSync(path.join(base,f)));
const oldDir=path.resolve(dir,'../chibi_layers_v1');
const cutout=read(dir,'mira_cutout.png'),W=cutout.width,H=cutout.height,N=W*H;
const shifts={Hair_FrontLock_ViewerLeft:[-3,0],Hair_FrontLock_ViewerRight:[3,0],Hair_MainVisible:[0,-2],Hat_MainVisible:[0,-2],Hat_Charm:[0,-2]};
function assemble(base,mode) {
  const manifest=JSON.parse(fs.readFileSync(path.join(base,'layers.json'),'utf8'));
  const out=new PNG({width:W,height:H});
  for(const g of [...manifest.groups].reverse())if(g.visible)
    for(const l of [...g.layers].reverse())if(l.visible) {
      const img=read(base,l.file);
      const shift=mode==='head'?(shifts[l.name]||[0,0]):g.name==='Costume'&&!l.name.includes('LegBoot')?
        [0,l.name.includes('Skirt')||l.name.includes('RearCape')?-1:-2]:[0,0];
      for(let y=0;y<img.height;y++)for(let x=0;x<img.width;x++) {
        const p=(y*img.width+x)*4,xx=x+l.x+shift[0],yy=y+l.y+shift[1];
        if(img.data[p+3]&&xx>=0&&xx<W&&yy>=0&&yy<H)img.data.copy(out.data,(yy*W+xx)*4,p,p+4);
      }
    }
  return out;
}
// Exclude exterior movement of the silhouette and already transparent hair gaps.
const dist=new Uint16Array(N).fill(65535),queue=new Int32Array(N);
let a=0,b=0;
for(let i=0;i<N;i++)if(!cutout.data[i*4+3]){dist[i]=0;queue[b++]=i;}
while(a<b){const i=queue[a++],x=i%W,y=Math.floor(i/W);
  for(const j of [x?i-1:-1,x<W-1?i+1:-1,y?i-W:-1,y<H-1?i+W:-1])
    if(j>=0&&dist[j]>dist[i]+1){dist[j]=dist[i]+1;queue[b++]=j;}
}
const holes=img=>{let n=0;for(let i=0;i<N;i++)if(dist[i]>6&&!img.data[i*4+3])n++;return n;};
const tests={};
for(const [mode,file] of [['head','preview_seam_shift_test.png'],['body','preview_body_shift_test.png']]) {
  const old=assemble(oldDir,mode),fresh=assemble(dir,mode),preview=read(dir,file);
  assert.deepEqual(fresh.data,preview.data,'Saved shift diagnostic must match native manifest');
  const before=holes(old),after=holes(fresh);
  assert(after<=before,'Seam cleanup regressed internal alpha coverage');
  tests[mode]={v1InternalTransparentPixels:before,v2InternalTransparentPixels:after,
    excludedExteriorBandPx:6,rigidShiftOnly:true};
}
const report=JSON.parse(fs.readFileSync(path.join(dir,'validation.json'),'utf8'));
report.seamDiagnostic=tests;
fs.writeFileSync(path.join(dir,'validation.json'),JSON.stringify(report,null,2)+'\n');
console.log(JSON.stringify(tests,null,2));
