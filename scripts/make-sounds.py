"""Desk: Cram's sounds, and Twofold's three, shaped from CC0 recordings (SOURCES.md).
python3 -I desk.py <recordings> <out>   needs numpy, scipy and ffmpeg"""
import subprocess,sys,os,numpy as np
from scipy import signal as sg
from scipy.io import wavfile
SR=48000; ROOT,OUT=sys.argv[1:3]; rng=np.random.default_rng(7)
ms=lambda t:int(t*SR/1000)
def rec(p,at=None,pre=2,channel=1):
    """A recording as mono, its low rumble gone, starting `pre` ms before the hit (or at `at` ms)."""
    b=subprocess.run(['ffmpeg','-v','error','-i',os.path.join(ROOT,p),'-ac','1','-ar',str(SR),'-f','f32le','-'],capture_output=True).stdout
    x=np.frombuffer(b,np.float32).astype(float); x=sg.sosfiltfilt(sg.butter(2,110,'hp',fs=SR,output='sos'),x)
    if at is None:
        e=np.sqrt(np.convolve(x**2,np.ones(48)/48,'same')); at=(np.argmax(e>e.max()*.1))/48-pre
    x=x[max(0,ms(at)):].copy(); x/=abs(x).max(); x[:48]*=np.linspace(0,1,48); return x
def speed(x,r): # varispeed: pitch and length together, like tape
    n=int(len(x)/r); return np.interp(np.arange(n)*r,np.arange(len(x)),sg.sosfiltfilt(sg.butter(6,min(.98,.95/r)*SR/2*.99,'lp',fs=SR,output='sos'),x) if r>1 else x)
def lp(x,f,o=2): return sg.sosfilt(sg.butter(o,f,'lp',fs=SR,output='sos'),x)
def hp(x,f,o=2): return sg.sosfilt(sg.butter(o,f,'hp',fs=SR,output='sos'),x)
def cut(x,t,fade): # ends in a fade, never cut off
    x=x[:ms(t+fade)].copy(); k=min(ms(fade),len(x)); x[-k:]*=np.cos(np.linspace(0,np.pi/2,k))**2; return x
def damp(x,t60): return x*10**(-3*np.arange(len(x))/ms(t60))
def darken(x,frm,to,t): # brightness goes first, as when felt or a finger rests on it
    k=np.exp(-np.arange(len(x))/ms(t)); return lp(x,frm)*k+lp(x,to)*(1-k)
def mix(*parts): # (sound, at ms, gain, pan -1..1)
    n=max(ms(p[1])+len(p[0]) for p in parts); o=np.zeros((2,n))
    for p in parts:
        x,at,g=p[:3]; a=((p[3] if len(p)>3 else 0)+1)*np.pi/4; i=ms(at)
        o[0,i:i+len(x)]+=x*g*np.cos(a)*1.414; o[1,i:i+len(x)]+=x*g*np.sin(a)*1.414
    return o
def room(y,wet,t60=130,dark=3500): # one small room for every sound
    n=ms(t60*1.3); ir=rng.standard_normal((2,n))*10**(-3*np.arange(n)/ms(t60)); ir[:,:ms(4)]=0
    ir=np.array([hp(lp(c,dark),300) for c in ir]); ir/=np.sqrt((ir**2).sum(1,keepdims=True))
    o=np.pad(y,((0,0),(0,n))); w=np.array([sg.fftconvolve(y[c],ir[c]) for c in (0,1)]); o[:,:w.shape[1]]+=wet*w; return o
def weigh(y): # the ear's weighting (BS.1770's two filters)
    a=sg.lfilter([1.53512486,-2.69169619,1.19839281],[1,-1.69065929,.73248077],y); return sg.lfilter([1,-2,1],[1,-1.99004745,.99007225],a)
def loud(y,w=50): e=np.convolve((weigh(y)**2).mean(0),np.ones(ms(w))/ms(w),'full'); return 10*np.log10(e.max())
def save(name,y,target,wet=.12,t60=130):
    y=room(y,wet,t60); y=y*10**((target-loud(y))/20)
    m=np.abs(y).max(0); last=np.where(m>10**(-72/20))[0][-1]; y=y[:,:last+1]; k=min(ms(12),y.shape[1]); y[:,-k:]*=np.linspace(1,0,k)
    assert abs(y).max()<.9,name; wavfile.write(f'{OUT}/{name}.wav',SR,(y.T*32767).round().astype(np.int16))
LAND=[300,370,440,510,570] # when the icons land, /dia-motions.md
Q,M,L=-33,-30,-27 # close, clear, ready
semi=lambda s:2**(s/12)

# Desk: real things on a desk, no notes
latch=rec('oga2/switch_01.ogg'); wood=rec('oga3/sfx100v2_wood_04.ogg'); knock=rec('oga1/wood_hit_05.ogg'); page=rec('oga4/Paper Sound - 1.wav',at=60); flip=rec('oga4/Paper Sound - 2.wav',at=60)
for i,(s,w,p) in enumerate([(0,.35,.10),(-.7,.45,.07),(.6,.3,.12),(-.3,.5,.08)]):
    save(f'close-{i+1}',mix((cut(darken(speed(latch,semi(s)),7000,1500,14),45,45),0,1),(cut(lp(speed(knock,1.5*semi(s)),1800),30,40),1,w),(cut(hp(page,900),50,70)*np.hanning(ms(120)),4,p,.15)),Q,.1)
sweep=cut(hp(lp(flip,5200),500),240,90); sweep*=np.hanning(len(sweep))**.7
for k in (2,3,4,5): # one tap for each icon that lands, the last with weight
    last=LAND[k-1]
    save(f'clear-{k}',mix((cut(sweep,last-300+240,90),0,.45,-.25),*[(cut(darken(speed(wood if j%2 else latch,semi([0,1.5,-1,2.2,-2.5][j])),6000,1300,12),40,50),t+[0,4,-5,3,0][j],[.7,.75,.7,.75,.75][j],[-.2,.1,-.05,.2,0][j]) for j,t in enumerate(LAND[:k])],(cut(lp(knock,1100),60,60),last+2,.55)),M,.14)
save('ready',mix((cut(darken(speed(knock,1.9),5000,1500,25),70,80),0,.8,-.1),(cut(darken(speed(knock,2.53),6000,1900,25),80,110),105,.7,.1),(cut(darken(latch,6000,1500,10),30,40),0,.25),(cut(darken(speed(latch,1.2),6000,1500,10),30,40),105,.2)),L,.2,180)

box=rec('oga2/wooded_box_open.ogg'); lid=rec('oga1/wood_misc_08.ogg'); block=rec('oga1/wood_hit_07.ogg')
crush=rec('oga4/Paper Crushed - 2.wav',at=40); rip=rec('oga4/Paper Crushed - 1.wav',at=40)
def knk(r,dark=1600,t=60): return cut(darken(speed(knock,r),5000,dark,20),t,70)
def tick(r=1.0): return cut(darken(speed(latch,r),6000,1500,12),35,45)
def swish(src,t,frm,to,hz): # paper passing: `frm`..`to` is where in `t` it is closest
    x=cut(hp(lp(src,hz),450),t,20)[:ms(t)]; n=len(x); k=int(n*to); return x*np.concatenate([np.linspace(0,1,k)**1.6,np.linspace(1,0,n-k)**1.3])
N=-30 # now and then
save('pin',mix((tick(1.25),0,.45),(knk(1.7),38,1)),N,.12)
save('fold',mix((swish(flip,320,0,.75,3800),0,.6,-.2),(knk(1.45,1300),300,1,.15)),N,.14)
save('snooze',mix((swish(speed(page,.8),260,0,.6,2400),0,.9,.1),(cut(lp(speed(lid,.85),1500),90,130),190,1)),N,.16,160)
save('wake',mix((cut(lp(speed(lid,1.12),2200),50,70),0,.65),(swish(page,200,0,.35,4200),30,.35,.1),(knk(2.3,2000),150,.8,.1)),N,.16,160)
save('download',mix((swish(flip,240,0,.85,4200),0,.8),(cut(darken(speed(block,1.25),3500,1100,30),80,120),225,1),(tick(.9),228,.3)),-28,.16,160)
save('connect',mix((tick(1.1),0,.6,-.55),(tick(1.3),95,.6,.55),(knk(2.1,1800,80),185,1),(tick(.85),187,.3)),L,.18,180)
save('done',mix((swish(page,260,0,.7,4800),0,.8,-.2),(knk(1.6,1400,80),170,.75,-.1),(knk(2.01,1600,80),290,.75,.08),(knk(2.53,1900,110),410,.9,0),(tick(1.2),412,.22)),L,.22,220)
# Twofold's
save('twofold-trash',mix((swish(crush,260,0,.35,4600),0,1.8,-.1),(cut(lp(speed(block,.95),1300),70,110),205,.9)),M,.16,160)
save('twofold-empty-trash',mix((swish(rip,520,0,.4,4800),0,3,-.15),(swish(crush,300,0,.4,3600),180,2.2,.2),(tick(.8),330,.35,.1),(cut(lp(speed(block,.8),1000),110,170),520,.95)),-27,.2,220)
save('twofold-copied',mix((swish(page,170,0,.7,4200),0,.8,-.1),(knk(1.25,1300,70),120,.8,-.05),(knk(1.68,1500,90),225,1,.05)),M,.16,170)
