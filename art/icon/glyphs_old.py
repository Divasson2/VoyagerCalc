# SPDX-License-Identifier: MIT
# Hand-built wide, heavy, closed-terminal glyphs in the style of the Voyager model badges.
from PIL import Image, ImageDraw, ImageChops
H=1000          # glyph height
S=int(H*0.22)   # stroke
RO=int(H*0.36)  # outer corner radius
RI=max(int(RO-S*0.9),int(H*0.06))
def blank(w): return Image.new("L",(w,H),0)
def ring(w,h=H,y=0,img=None):
    img=img or blank(w); d=ImageDraw.Draw(img)
    d.rounded_rectangle([0,y,w-1,y+h-1],min(RO,h//2),fill=255)
    d.rounded_rectangle([S,y+S,w-1-S,y+h-1-S],min(RI,(h-2*S)//2),fill=0)
    return img
def cut(img,box):
    ImageDraw.Draw(img).rectangle(box,fill=0); return img
def g1():
    w=int(H*0.56); im=blank(w); d=ImageDraw.Draw(im)
    d.rectangle([w-S-int(H*0.04),0,w-1-int(H*0.04),H-1],fill=255)               # stem
    d.polygon([(0,int(H*0.10)),(w-S-int(H*0.04),0),(w-S-int(H*0.04),S),(int(H*0.10),int(H*0.10)+S)],fill=255)  # flag
    return im
def gC():
    w=int(H*1.05); im=ring(w)
    gap=int(H*0.30); return cut(im,[w-S-2,(H-gap)//2,w,(H+gap)//2])
def g5():
    w=int(H*1.0); im=blank(w); d=ImageDraw.Draw(im)
    mid=int(H*0.40)
    d.rectangle([0,0,w-1,S-1],fill=255)                         # top bar
    d.rectangle([0,0,S-1,mid+S-1],fill=255)                     # left stem
    low=ring(w,H-mid,mid)                                       # lower bowl
    turn=int(S*0.40)
    cut(low,[0,mid+S,S+2,H-1-S-turn+int(S*0.0)])                # open the bowl on the left, keep a short upturn
    cut(low,[0,mid,int(S*0.0),mid])                             # no-op guard
    im=ImageChops.lighter(im,low)
    # square the top-left of the bowl into the stem
    d=ImageDraw.Draw(im); d.rectangle([0,mid,S-1,mid+S-1],fill=255)
    return im
def g2():
    return g5().transpose(Image.FLIP_TOP_BOTTOM).transpose(Image.FLIP_LEFT_RIGHT).transpose(Image.FLIP_LEFT_RIGHT) if False else _g2()
def _g2():
    w=int(H*1.0); im=blank(w); d=ImageDraw.Draw(im)
    mid=int(H*0.60)-S
    upper=ring(w,mid+S,0)
    turn=int(S*0.40)
    cut(upper,[0,S+turn,S+2,mid+S])                             # open upper bowl on the left, short downturn
    cut(upper,[0,mid,w-1-S-RI//2,mid+S])                        # remove bowl bottom except right curve
    im=ImageChops.lighter(im,upper); d=ImageDraw.Draw(im)
    # middle bar from right curve to left, then left stem down, bottom bar
    d.rounded_rectangle([0,mid-int(S*0.0),w-1,mid+S-1+int(S*0.0)],int(S*0.2),fill=255)
    # round the right join: rely on ring's bottom-right corner already drawn
    d.rectangle([0,mid,S-1,H-1],fill=255)
    d.rectangle([0,H-S,w-1,H-1],fill=255)
    return im
def g6():
    w=int(H*1.0); im=ring(w); mid=int(H*0.42)
    turn=int(S*0.40)
    cut(im,[w-S-2,S+turn,w,mid+S])                              # open right side above the bowl
    low=ring(w,H-mid,mid)
    im=ImageChops.lighter(im,low)
    return im
G={"1":g1,"2":g2,"5":g5,"6":g6,"C":gC}
def word(t,track=int(H*0.10)):
    gl=[G[c]() for c in t]
    W=sum(g.width for g in gl)+track*(len(gl)-1)
    out=Image.new("L",(W,H),0); x=0
    for g in gl: out.paste(g,(x,0)); x+=g.width+track
    return out
if __name__=="__main__":
    im=Image.new("L",(3400*1,3300),0)
    for i,t in enumerate(["12C","15C","16C"]):
        w=word(t); im.paste(w,(50,50+i*1100))
    im.resize((1020,990)).save("glyphs-test.png")
