# Epic/legendary skin art (cut + pieces: the supplied emblem pictures, tiles: gun artwork, emb: emblems, snd: the first synthesized kill sounds, no longer used: the game has the supplied recordings). Set U to the folder with the original pictures and sounds.
import numpy as np, wave, subprocess, shutil
from scipy.signal import butter,sosfilt,fftconvolve
R=44100; g=np.random.default_rng(3)
def T(d): return np.arange(int(R*d))/R
def env(t,a,d): return np.minimum(t/a,1)*np.exp(-np.maximum(t-a,0)/d)
def filt(x,lo,hi): return sosfilt(butter(2,[lo,hi],'band',fs=R,output='sos'),x)
def sw(t,f0,f1,k): f=f1+(f0-f1)*np.exp(-t/k); return 2*np.pi*np.cumsum(f)/R
def add(b,x,at,v=1):
    x=x.copy(); f=min(500,len(x)//4); x[-f:]*=np.linspace(1,0,f)
    i=int(at*R); n=min(len(x),len(b)-i); b[i:i+n]+=x[:n]*v
def verb(x,d=.9,mix=.3,hi=6000): t=T(d); ir=filt(g.standard_normal(len(t))*np.exp(-t/(d/4.5)),200,hi); ir/=np.sqrt((ir**2).sum()); w=fftconvolve(x,ir)[:len(x)]; return x+w*mix
def out(b,n,rms=-18):
    b=b-b.mean(); f=int(.06*R); b[-f:]*=np.linspace(1,0,f); b=np.tanh(b/np.abs(b).max()*1.6); a=b[:int(.7*R)]; b*=10**(rms/20)/np.sqrt((a**2).mean()); p=np.abs(b).max(); b*=min(1,.8/p)
    w=wave.open(f'out/kill_{n}.wav','wb'); w.setparams((1,2,R,0,'NONE','')); w.writeframes((b*32767).astype(np.int16).tobytes()); w.close()
# neon: quick rising digital arpeggio, zap and a bright ping
b=np.zeros(int(1.2*R))
for i,f in enumerate([523.25,783.99,1046.5,1567.98]): t=T(.22); p=2*np.pi*f*t; add(b,(np.sign(np.sin(p))*.35+np.sin(p)*.6+np.sin(2.003*p)*.25)*env(t,.002,.055),.045*i,.6+.1*i)
t=T(.3); add(b,np.sin(sw(t,3200,140,.05)+3*np.sin(2*np.pi*90*t))*env(t,.001,.07),.0,.7); t=T(.8); add(b,(np.sin(2*np.pi*2093*t)+.5*np.sin(2*np.pi*3135.9*t))*env(t,.002,.2),.19,.55); t=T(.35); add(b,np.sin(sw(t,170,55,.05))*env(t,.002,.11),.0,1.0); out(verb(b,.8,.35),'neon')
# dragon: a deep growl that opens into a roar of fire
b=np.zeros(int(1.4*R)); t=T(1.15); f=78+34*np.sin(np.pi*np.clip(t/.8,0,1))-26*t; ph=2*np.pi*np.cumsum(f*(1+.03*np.sin(2*np.pi*27*t)))/R; saw=sum(np.sin(k*ph)/k for k in range(1,26)); gr=saw*(.55+.45*np.sin(2*np.pi*31*t+2*np.sin(2*np.pi*5*t))); e=np.minimum(t/.07,1)*np.exp(-np.maximum(t-.45,0)/.2); gr=np.tanh(2.4*(filt(gr,90,900)+.8*filt(gr,900,2300)))*e; fr=filt(g.standard_normal(len(t)),250,3800)*(np.minimum(t/.18,1)*np.exp(-np.maximum(t-.3,0)/.24))*(.7+.3*filt(g.standard_normal(len(t)),5,30)*8); add(b,gr,0,.9); add(b,fr/np.abs(fr).max(),.05,.65); t=T(.5); add(b,np.sin(sw(t,130,38,.07))*env(t,.003,.17),0,1.2); out(verb(b,.7,.25,3500),'dragon')
# galaxy: deep drop, then a wide shimmering chord
b=np.zeros(int(2.0*R)); t=T(.7); add(b,np.sin(sw(t,240,34,.12))*env(t,.004,.26),0,1.2); t=T(1.8)
for i,f in enumerate([293.66,440,587.33,880,1318.5,1760]): add(b,(np.sin(2*np.pi*f*t+.8*np.sin(2*np.pi*4.5*t+i))+.5*np.sin(2*np.pi*f*1.005*t))*np.minimum(t/.03,1)*np.exp(-t/.5),.06+.035*i,.30)
for i in range(14): t=T(.35); f=g.choice([1760,2349.3,2637,3520,3951]); add(b,np.sin(2*np.pi*f*t)*env(t,.002,.07),.15+.075*i,.16*(1-i/18))
out(verb(b,1.7,.7),'galaxy')
# tiger: snarl and a royal gong
b=np.zeros(int(1.7*R)); t=T(.55); f=150-95*t+18*np.sin(2*np.pi*3*t); ph=2*np.pi*np.cumsum(f)/R; saw=sum(np.sin(k*ph)/k for k in range(1,22)); sn=np.tanh(2.6*(filt(saw,140,1100)+.7*filt(saw+.5*g.standard_normal(len(t)),1200,3200))*(.5+.5*np.sin(2*np.pi*38*t)))*np.minimum(t/.025,1)*np.exp(-np.maximum(t-.22,0)/.1); add(b,sn,0,.75); t=T(1.55)
for r,v,d in((1,1,.6),(1.48,.7,.5),(2.03,.65,.42),(2.74,.5,.3),(3.61,.35,.2),(5.4,.25,.12)): add(b,np.sin(2*np.pi*147*r*t+.3*np.sin(2*np.pi*3*t))*env(t,.003,d),.14,.55*v)
t=T(.12); add(b,filt(g.standard_normal(len(t)),800,6000)*env(t,.001,.025),.14,.5); out(verb(b,1.2,.4),'tiger')
U='/mnt/user-data/uploads/'
for n,f in dict(devil='a5c6e99c-Devils-Drive',magma='3502d12b-Magma-Blast',nightmare='f7670d2c-Nightmare-Tangle').items(): shutil.copyfile(U+f+'.wav',f'out/kill_{n}.wav')
import glob
for f in sorted(glob.glob('out/kill_*.wav')):
    w=wave.open(f); ch=w.getnchannels(); d=np.frombuffer(w.readframes(9**9),np.int16).reshape(-1,ch)/32768; q=d[:int(.7*w.getframerate())]; print(f,ch,w.getframerate(),round(len(d)/w.getframerate(),2),'peak %.2f rms0.7s %.1f'%(np.abs(d).max(),20*np.log10(np.sqrt((q**2).mean()))))
