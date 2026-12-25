"""Desk: the welcome window's sounds (CraCore WelcomeSound): soft swells that go with a movement, and one gentle landing.

All from recorded piano strings, whose ringing is spread into a pad, so nothing is a synthetic tone. Needs numpy, scipy and
ffmpeg, and the notes named below as piano/<note>.aiff, from https://theremin.music.uiowa.edu/MIS.html (free for any use).
Writes resources/music/*.mp3.
"""
import subprocess,numpy as np
from scipy.signal import fftconvolve,butter,sosfilt
R=48000
def load(n):
    b=subprocess.run(['ffmpeg','-v','error','-i',f'piano/{n}.aiff','-f','f32le','-ac','2','-ar',str(R),'-'],capture_output=True).stdout
    a=np.frombuffer(b,np.float32).reshape(-1,2).astype(float);e=np.abs(a).max(1);i=np.argmax(e>e.max()*.04);a=a[max(0,i-96):];return a/np.abs(a).max()
S={n:load(n) for n in 'D2 A2 D3 A3 D4 Gb4 A4 E5'.split()}
rng=np.random.default_rng(7);t=np.arange(int(2.8*R))/R
def f(x,kind,hz,n=2): return sosfilt(butter(n,hz,kind,fs=R,output='sos'),x,axis=0)
ir=f(rng.normal(size=(len(t),2))*np.exp(-t*2.4)[:,None]*np.minimum(1,t/.05)[:,None],'band',[180,3800]);ir/=np.sqrt((ir**2).sum(0))
def pad(n,L):
    a=S[n][int(.35*R):int(3.2*R)];env=np.exp(-np.arange(len(a))/R*0)[:,None];p=np.sqrt(np.convolve((a**2).mean(1),np.ones(4800)/4800,'same'))[:,None]+1e-4;a=a/p*env
    g=int(.42*R);w=np.hanning(g)[:,None];o=np.zeros((int(L*R)+2*g,2));i=0
    while i<len(o)-g:
        j=rng.integers(0,len(a)-g);c=a[j:j+g]*w;o[i:i+g]+=c if rng.random()<.5 else c[:,::-1];i+=g//6
    o=o[g:g+int(L*R)];return o/np.sqrt((o**2).mean())
def swell(L,at,rise,fall):
    k=np.arange(int(L*R))/R-at;return np.where(k<0,np.sin(np.clip(1+k/rise,0,1)*np.pi/2)**2.4,np.exp(-np.maximum(k,0)/fall))[:,None]
def chord(ns,L): return sum(pad(n,L)*v for n,v in ns.items())/np.sqrt(sum(v*v for v in ns.values()))
def air(L): return f(rng.normal(size=(int(L*R),2)),'band',[450,2200])/.27
def strike(o,n,at,v,dark):
    a=f(S[n],'low',dark)[:len(o)-int(at*R)].copy();a*=np.minimum(1,np.arange(len(a))/(.012*R))[:,None];o[int(at*R):int(at*R)+len(a)]+=a*v
WARM={'D3':1,'A3':.8,'D4':.5};OPEN={'D3':1,'A3':.9,'D4':.7,'Gb4':.55,'A4':.4,'E5':.16}
def save(o,name,peak,wet=.3,tail=.6):
    w=np.stack([fftconvolve(o[:,c],ir[:,c])[:len(o)] for c in(0,1)],1);o=f(o+w*wet,'high',70);k=int(tail*R);o[-k:]*=(np.cos(np.linspace(0,np.pi,k))[:,None]+1)/2;o[:480]*=np.linspace(0,1,480)[:,None]
    q=np.sqrt(np.convolve((o**2).mean(1),np.ones(2400)/2400,'valid')).max();o*=10**(peak/20)/q;assert np.abs(o).max()<.95,(name,np.abs(o).max())
    subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ar',str(R),'-ac','2','-i','-','-b:a','160k',f'resources/music/{name}.mp3'],input=o.astype(np.float32).tobytes(),check=True)
# the opening: 0.5 the colours come in and circle, 2.5-3.3 they curl into the mark, 3.72 the waves rise, 4.65 the mark is in its place
L=9.5;k=np.arange(int(L*R))/R
o=f(chord({'D2':.6,'A2':.8,'D3':1,'A3':.4},L),'low',700)*.05*(np.clip(k/1.2,0,1)*np.clip((L-.5-k)/4,0,1))[:,None]
o+=f(chord(WARM,L),'low',1100)*.17*swell(L,1.45,1.1,.42)
o+=f(chord(WARM|{'A4':.3},L),'low',1500)*.24*swell(L,3.5,1.15,.30)+air(L)*.012*swell(L,3.45,.8,.2)
o+=f(chord(OPEN,L),'low',2000)*.30*swell(L,4.25,.55,1.25)
for n,v in [('D2',.5),('A2',.42),('D3',.42),('A3',.24),('Gb4',.13)]: strike(o,n,3.72,v,900)
strike(o,'D4',4.65,.12,1400);strike(o,'A4',4.65,.06,1400)
save(o,'opening',-17.5,.35,2.2)
def move(name,L,peak,rise,fall,notes,level,touch=(),low=1500,a=.03):
    o=f(chord(notes,L),'low',low)*.2*swell(L,peak,rise,fall)+air(L)*a*swell(L,peak*.9,rise*.8,fall*.7)
    for n,at,v in touch: strike(o,n,at,v,1000)
    save(o,name,level,.28)
move('aside',2.4,.42,.42,.22,WARM,-28,[('D3',.74,.16),('A3',.74,.09)])
move('home',4.2,.5,.5,.5,OPEN,-23,[('D2',.72,.3),('A2',.72,.3),('D3',.72,.3),('A3',.72,.16)])
move('away',1.5,.42,.36,.14,{'A3':1,'D4':.7},-31,[('A3',.62,.10)],a=.05)
move('join',1.5,.26,.24,.13,WARM,-30,[('D3',.40,.18),('A3',.40,.08)])
move('rise',1.2,.20,.18,.11,{'A3':1,'D4':.8},-32,(),a=.035)
for n in ('opening','aside','home','away','join','rise'):
    x=np.frombuffer(subprocess.run(['ffmpeg','-v','error','-i',f'resources/music/{n}.mp3','-f','f32le','-ac','1','-ar',str(R),'-'],capture_output=True).stdout,np.float32)
    e=np.array([20*np.log10(np.sqrt((x[i:i+2400]**2).mean())+1e-9) for i in range(0,len(x)-2400,2400)]);h=np.abs(np.fft.rfft(x))**2;q=np.fft.rfftfreq(len(x),1/R)
    print(n,round(len(x)/R,1),'s peak',round(float(np.abs(x).max()),2),'loudest at',e.argmax()*.05,'centre',int((h*q).sum()/h.sum()),'Hz',' '.join(str(int(v)) for v in e[::(5 if n=='opening' else 2)]))
