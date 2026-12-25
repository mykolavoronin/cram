# The note's handwriting: Caveat (OFL) outlined at the size it is drawn, to lines within 0.02 pt.
from fontTools.ttLib import TTFont
from fontTools.pens.recordingPen import DecomposingRecordingPen
import json, math
L=["seeds for May","call Anna","paint door","new song"]
t=TTFont('fonts/Caveat5Bwght5D.ttf'); g=t.getGlyphSet(location={'wght':700}); c=t.getBestCmap()
k=20.5/max(sum(g[c[ord(h)]].width for h in s) for s in L)
def rdp(p,e):
    if len(p)<3: return p
    (x0,y0),(x1,y1)=p[0],p[-1]; d=math.hypot(x1-x0,y1-y0)
    v=[abs((x1-x0)*(y0-y)-(x0-x)*(y1-y0))/d if d else math.hypot(x-x0,y-y0) for x,y in p]; i=max(range(len(p)),key=v.__getitem__)
    return rdp(p[:i+1],e)[:-1]+rdp(p[i:],e) if v[i]>e else [p[0],p[-1]]
n=lambda v:f"{v:.2f}".rstrip('0').rstrip('.')
out=''
for i,s in enumerate(L):
    x=17.2
    for h in s:
        name=c[ord(h)]; pen=DecomposingRecordingPen(g); g[name].draw(pen); T=lambda p:(p[0]*k+x,20.8+i*4.6-p[1]*k); pts=[]
        for op,a in pen.value:
            if op=='moveTo': pts=[T(a[0])]
            elif op=='lineTo': pts.append(T(a[0]))
            elif op=='qCurveTo':
                q=list(a); segs=[(q[j],((q[j][0]+q[j+1][0])/2,(q[j][1]+q[j+1][1])/2) if j<len(q)-2 else q[-1]) for j in range(len(q)-1)]
                for b,e in segs:
                    p0=pts[-1]; b,e=T(b),T(e)
                    pts+=[((1-u)**2*p0[0]+2*u*(1-u)*b[0]+u*u*e[0],(1-u)**2*p0[1]+2*u*(1-u)*b[1]+u*u*e[1]) for u in (.25,.5,.75,1)]
            elif op=='curveTo': raise SystemExit('cubic')
            elif op=='closePath': r=rdp(pts,.02); out+='M'+'L'.join(f"{n(a)} {n(b)}" for a,b in r)+'Z'
        x+=g[name].width*k
open('hand1.js','w').write('globalThis.HAND='+json.dumps(out)+';'); print(len(out))
