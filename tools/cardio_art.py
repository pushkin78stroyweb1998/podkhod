"""Draw original monochrome cardio sequences, 6 x 4 frames plus two stills. Run before export_library.py."""
from PIL import Image, ImageDraw
from math import sin, cos, pi, hypot, sqrt
from pathlib import Path
from cardio_cards import CARDS

ROOT = Path(__file__).resolve().parents[1] / 'App/Resources'
S=4
D=320
ink=23

def add(a,x,y): return a[0]+x,a[1]+y
def mix(a,b,x): return (a[0]*(1-x)+b[0]*x,a[1]*(1-x)+b[1]*x)
def pos(a): return (round(a[0]*S),round(a[1]*S))
def frame(key,t):
    im=Image.new('L',(D*S,D*S),255); d=ImageDraw.Draw(im)
    def poly(pts,c=255,w=1.6,line=ink):
        d.polygon(list(map(pos,pts)),fill=c)
        if w: d.line(list(map(pos,pts+[pts[0]])),fill=line,width=round(w*S),joint='curve')
    def dot(p,r,c=255,w=1.6,edge=ink):
        d.ellipse([pos(add(p,-r,-r)),pos(add(p,r,r))],fill=c,outline=edge,width=round(w*S))
    def ln(a,b,w=2,c=ink):
        d.line([pos(a),pos(b)],fill=c,width=round(w*S));dot(a,w/2,c,0);dot(b,w/2,c,0)
    def tube(a,b,w=7,c=230):
        ln(a,b,w,ink);ln(a,b,w-3,c)
    def joint(a,b,l,sign=1):
        x,y=b[0]-a[0],b[1]-a[1];m=hypot(x,y) or 1
        h=sign*sqrt(max(0,l*l-m*m/4))/m
        return add(mix(a,b,.5),h*y,-h*x)
    def limb(a,b,r,s,col):
        x,y=b[0]-a[0],b[1]-a[1];m=hypot(x,y) or 1
        def at(p,k): return add(p,k*y/m,-k*x/m)
        poly([at(a,-r),at(a,r),at(b,s),at(b,-s)],col)
        dot(a,r,col);dot(b,s,col)
        ln(a,b,1.35*min(r,s),col)
    def wheel(pt,r):
        dot(pt,r,234,2);dot(pt,r-5,255);dot(pt,r*.57,232);dot(pt,5,85)
    def console(x,y):
        tube((x,y),(x-11,y-22),13,62);ln((x-5,y-3),(x-12,y-17),2,200)
    def ease(x): return .5-.5*cos(pi*max(0,min(1,x)))
    p=2*pi*t
    row=key=='rower';bike=key=='bike';walk=key=='treadmill';ell=key=='elliptical';stairs=key=='stairs'
    ln((19,292),(301,292),1.2,166)
    if row:
        t=(t/.42 if t<.42 else (1-t)/.58)
        push=ease(t/.65); swing=ease((t-.34)/.48);pull=ease((t-.64)/.36)
        H=(156-66*push,217); B=add(H,25-45*swing,-70)
        tube((30,286),(37,240));tube((27,239),(225,239),10);tube((199,239),(218,287),11)
        ln((21,287),(53,287),7);ln((197,287),(273,287),7)
        tube((218,287),(256,204),13);wheel((256,193),35);tube((252,163),(243,126));console(243,126)
        ln((H[0]-12,231),(H[0]+12,231),11);ln((H[0]-15,227),(H[0]+15,227),9)
        tube((199,239),(217,202),8); hand=add(B,74-40*pull,8+23*pull);ln(hand,(258,171),2)
    else:
        tube((40,284),(283,284),10);ln((41,288),(67,288),6);ln((256,288),(281,288),6)
        if bike:
            H=(113,135);B=(149,71);hand=(208,125)
            tube((109,144),(151,217),12);ln((96,146),(132,146),9)
            tube((76,279),(147,217),14);tube((147,217),(225,273),18)
            wheel((213,229),43);tube((143,220),(206,141),14);tube((204,141),(228,97),9);console(228,97)
            ln((198,129),(218,124),7);wheel((148,220),23)
        elif stairs:
            H=(126,122-3*cos(2*p));B=add(H,13,-70);hand=(204,87)
            tube((242,280),(242,84),12);tube((242,84),(207,84),9);console(242,84)
            tube((200,87),(118,113));tube((195,87),(234,119));tube((58,278),(231,155),13)
            for i in range(-2,4):
                k=i-(2*t%1);x=92+40*k;y=233-28*k
                if 38<x<206:
                    ln((x,y),(x+40,y),5);ln((x+40,y),(x+40,y-28),2)
        elif walk:
            H=(142,158-3*sin(2*p));B=add(H,6,-74)
            tube((27,277),(277,277),17,204);ln((27,268),(277,268),3)
            for x in range(35,275,24):ln((x,276),(x+9,276),1,100)
            tube((278,279),(251,118),13);console(251,118);tube((248,127),(205,143),8)
        else:
            H=(140,133-2*cos(2*p));B=add(H,10,-72)
            tube((244,279),(225,95),12);console(225,95)
            if ell:
                wheel((65,242),37);tube((218,153),(242,277),13)
            else:
                wheel((229,229),30);tube((227,122),(181,129),9);tube((181,129),(207,102),8);hand=(202,108)
    legs=[];arms=[]
    for i in [1,0]:
        q=p+pi*i; z=(t+i*.5)%1;h=add(H,4*i,-2*i);b=add(B,4*i,-2*i)
        if row:
            foot=(196+4*i,225-3*i);knee=joint(h,foot,54)
        elif bike:
            pedal=(148+26*cos(q),220+26*sin(q));foot=add(pedal,-10,-11)
            tube((148,220),pedal,6);ln(add(pedal,-10,0),add(pedal,10,0),4)
        elif walk:
            foot=(141+40*cos(q),257+min(0,23*sin(q)))
            elbow=add(b,-8-19*cos(q),36-6*cos(q)**2);hand=add(elbow,34,-8-22*cos(q+pi))
        elif stairs:
            u=2*z if z<.5 else 2-2*z
            foot=(144-40*u,194+28*u-(19*sin(pi*u) if z>.5 else 0))
        elif ell:
            foot=(139+34*cos(q),222+16*sin(q));hand=(192-23*cos(q),81+3*sin(q))
            tip=add(foot,45,11);tube((65+32*cos(q),242+32*sin(q)),tip,6);tube(tip,(210,151),7);tube((210,151),hand,7);ln(hand,add(hand,-3,-14),8)
        else:
            foot=(130+6*i,219+20*cos(q));tube(add(foot,-12,12),(228,224),9)
        if not walk and not stairs and not row:ln(add(foot,-13,12),add(foot,29,12),5)
        if not row:knee=joint(h,foot,56)
        if not walk:elbow=joint(b,hand,40,-1)
        legs.append((h,knee,foot,i));arms.append((b,elbow,hand,i))
    def arm(b,e,a,i):
        c=212 if i else 255
        limb(b,e,9,6,c);limb(e,a,6.6,4,c);dot(a,5.6,c)
        if not i:ln(add(e,0,-1),mix(e,a,.45),.9,100)
    def leg(h,k,f,i):
        c=212 if i else 255
        limb(h,k,13,8.5,c);limb(k,f,8,5,c);limb(h,mix(h,k,.59),14,12,100 if i else 55)
        if row:
            tube(add(f,-2,7),add(f,13,-18),12,c);ln(add(f,4,9),add(f,19,-16),2)
        else:
            poly([add(f,x,y) for x,y in [(-7,-3),(3,0),(8,-2),(14,3),(23,5),(25,10),(-9,10)]],c)
            ln(add(f,-8,7),add(f,23,7),1);ln(add(f,7,0),add(f,14,4),2)
    arm(*arms[0]); leg(*legs[0]);leg(*legs[1]);
    neck=add(B,4,-12);limb(B,neck,9,7,255)
    poly([add(H,-14,0),add(mix(H,B,.4),-12,0),add(B,-14,6),add(B,-6,-8),add(B,11,-7),add(B,18,14),add(H,14,-22),add(H,15,-3)],244)
    ln(add(H,-12,-4),add(H,13,-7),2);ln(add(H,7,-14),add(H,12,-17),1)
    face=add(B,7,-23)
    poly([add(face,x,y) for x,y in [(-9,8),(-12,-2),(-9,-12),(-2,-15),(8,-13),(12,-7),(12,0),(15,5),(12,6),(10,13),(2,13)]],255)
    poly([add(face,x,y) for x,y in [(-9,7),(-13,-3),(-11,-11),(-4,-15),(8,-14),(13,-10),(10,-6),(4,-7),(1,0),(-5,0),(-5,6)]],50)
    dot(add(face,-2,2),2.6,255,1);ln(add(face,8,-2),add(face,10,-2),1.3)
    arm(*arms[1]);return im.resize((D,D),Image.Resampling.LANCZOS)

if __name__=='__main__':
    for card in CARDS:
        uid=card['id'];sheet=Image.new('L',(6*D,4*D),255)
        for n in range(24):
            im=frame(uid[7:],n/24);sheet.paste(im,(n%6*D,n//6*D))
            if n in [0,9]:im.save(ROOT/f'{uid}_{1 if n==0 else 2}.jpg',quality=95)
        sheet.save(ROOT/f'{uid}_motion.jpg',quality=94,optimize=True)
