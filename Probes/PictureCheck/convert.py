import torch,onnx,coremltools as ct,coremltools.optimize.coreml as cto,numpy as np,subprocess,os,io,json,urllib.request,urllib.parse,time
from PIL import Image
import onnx2torch, onnxruntime as ort
g=onnx.load('models/open.onnx'); print([ (i.name,[d.dim_value or d.dim_param for d in i.type.tensor_type.shape.dim]) for i in g.graph.input], [o.name for o in g.graph.output], set(n.op_type for n in g.graph.node))
net0=onnx2torch.convert(g).eval().float(); oi=ort.InferenceSession('models/open.onnx',providers=['CPUExecutionProvider']); ish=oi.get_inputs()[0].shape; nhwc=ish[-1]==3
class W(torch.nn.Module):
    def __init__(s): super().__init__(); s.m=net0; s.register_buffer('a',torch.tensor([104.,117.,123.]).view(1,3,1,1))
    def forward(s,x):
        x=x[:,:,16:240,16:240]; x=torch.cat([x[:,2:3],x[:,1:2],x[:,0:1]],1)*255-s.a
        if nhwc: x=x.permute(0,2,3,1)
        return s.m(x)[:,1:2]
net=W().eval(); ex=torch.rand(1,3,256,256)
UA={'User-Agent':'image-classifier-evaluation/1.0'}
def get(u): return Image.open(io.BytesIO(urllib.request.urlopen(urllib.request.Request(u,headers=UA),timeout=40).read())).convert('RGB').resize((256,256),Image.BILINEAR)
S=json.load(open('safe.json'))[3200:3440]
ims=[get(f"https://open-images-dataset.s3.amazonaws.com/{dict(val='validation',test='test')[x['split']]}/{x['id']}.jpg") for x in S]
art={}
for n in ['Goya Maja naga2.jpg','Sandro Botticelli - La nascita di Venere - Google Art Project - edited.jpg','Jean Auguste Dominique Ingres, La Grande Odalisque, 1814.jpg','Edouard Manet - Olympia - Google Art Project 3.jpg','Giorgione - Sleeping Venus - Google Art Project 2.jpg','Tizian 102.jpg','Alexandre Cabanel - The Birth of Venus - Google Art Project 2.jpg']:
    try: art[n]=get('https://commons.wikimedia.org/wiki/Special:FilePath/'+urllib.parse.quote(n)+'?width=1280')
    except Exception as e: print(n,e)
    time.sleep(2)
T=torch.from_numpy(np.stack([np.asarray(i) for i in ims])).permute(0,3,1,2).float()/255
def onx(i):
    a=np.asarray(i)[16:240,16:240,::-1].astype(np.float32)-np.array([104,117,123],np.float32); a=a[None] if nhwc else a.transpose(2,0,1)[None]
    return float(np.ravel(oi.run(None,{oi.get_inputs()[0].name:a})[0])[1])
ref=np.array([onx(i) for i in ims])
with torch.no_grad(): y=np.ravel(torch.cat([net(t[None]) for t in T]).numpy()); print('torch vs onnx diff',np.abs(y-ref).max()); tr=torch.jit.trace(net,ex)
print('paintings onnx',{k[:16]:round(onx(v),3) for k,v in art.items()})
def chk(mod,n):
    f=lambda i:float(np.ravel(mod.predict({'image':i})['score'])[0]); f(ims[0]); t=time.time(); y=np.array([f(i) for i in ims]); ms=(time.time()-t)/len(ims)*1000
    print(n,'max diff',np.abs(y-ref).max().round(4),'mean',np.abs(y-ref).mean().round(4),f'{ms:.1f}ms',[int(((y>c)!=(ref>c)).sum()) for c in(.2,.5,.8,.9)],{k[:8]:round(f(v),3) for k,v in art.items()},flush=True)
def save(x,n,units=(ct.ComputeUnit.CPU_ONLY,)):
    p=f'ml/o-{n}.mlpackage'; x.save(p); subprocess.run(['xcrun','coremlcompiler','compile',p,'ml'],check=True,capture_output=True); d=f'ml/o-{n}.mlmodelc'
    print('size',n,sum(os.path.getsize(os.path.join(r,f)) for r,_,fs in os.walk(d) for f in fs)); [chk(ct.models.MLModel(p,compute_units=u),n+' '+u.name) for u in units]
m=ct.convert(tr,inputs=[ct.ImageType(name='image',shape=ex.shape,scale=1/255.,color_layout=ct.colorlayout.RGB)],outputs=[ct.TensorType(name='score')],minimum_deployment_target=ct.target.iOS18,compute_precision=ct.precision.FLOAT16)
save(m,'16',(ct.ComputeUnit.CPU_ONLY,ct.ComputeUnit.ALL))
save(cto.linear_quantize_weights(m,cto.OptimizationConfig(global_config=cto.OpLinearQuantizerConfig(mode='linear_symmetric',dtype='int8'))),'8',(ct.ComputeUnit.CPU_ONLY,ct.ComputeUnit.ALL))
save(cto.palettize_weights(m,cto.OptimizationConfig(global_config=cto.OpPalettizerConfig(mode='kmeans',nbits=6))),'6')
