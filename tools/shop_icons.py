from PIL import Image, ImageDraw, ImageFilter, ImageFont
import math
S=2048
CREAM=(255,248,232); BISCUIT=(226,204,166); COCOA=(92,64,51)
LEAF=(132,206,112); SUN=(255,214,92); LILAC=(190,160,236); BERRY=(240,130,160); SKY=(140,206,238)
F=ImageFont.truetype('/tmp/fonts/Fredoka.ttf', 300)
try: F.set_variation_by_name('Bold')
except Exception: pass

def shade(c,k): return tuple(max(0,min(255,int(v*k))) for v in c)

def base(col):
    im=Image.new('RGBA',(S,S),(0,0,0,0)); d=ImageDraw.Draw(im)
    d.rounded_rectangle([40,40,S-40,S-40],radius=420,fill=CREAM)
    d.rounded_rectangle([130,130,S-130,S-130],radius=340,fill=col)
    # soft lighter glow top-left
    glow=Image.new('L',(S,S),0); gd=ImageDraw.Draw(glow)
    gd.ellipse([250,200,1500,1300],fill=120); glow=glow.filter(ImageFilter.GaussianBlur(220))
    hl=Image.new('RGBA',(S,S),(255,255,255,0)); hl.putalpha(glow)
    mask=Image.new('L',(S,S),0); ImageDraw.Draw(mask).rounded_rectangle([130,130,S-130,S-130],radius=340,fill=255)
    hl.putalpha(Image.composite(glow,Image.new('L',(S,S),0),mask))
    im=Image.alpha_composite(im,hl)
    # little dots pattern
    d=ImageDraw.Draw(im)
    for i in range(7):
        for j in range(7):
            if (i+j)%2==0:
                x=260+i*255; y=260+j*255
                d.ellipse([x-18,y-18,x+18,y+18],fill=shade(col,1.07))
    return im

def sticker(im, layer):
    # white outline + soft shadow around motif layer
    a=layer.split()[3]
    out=a.filter(ImageFilter.MaxFilter(61))
    sh=out.filter(ImageFilter.GaussianBlur(30))
    shadow=Image.new('RGBA',(S,S),COCOA+(0,)); shadow.putalpha(sh.point(lambda v:int(v*0.35)))
    shadow=shadow.transform((S,S),Image.AFFINE,(1,0,0,0,1,-40))
    white=Image.new('RGBA',(S,S),(255,255,255,0)); white.putalpha(out)
    im=Image.alpha_composite(im,shadow); im=Image.alpha_composite(im,white); im=Image.alpha_composite(im,layer)
    return im

def sparkle(d,x,y,r,col=(255,255,255)):
    pts=[]
    for k in range(8):
        ang=k*math.pi/4; rr=r if k%2==0 else r*0.32
        pts.append((x+rr*math.cos(ang),y+rr*math.sin(ang)))
    d.polygon(pts,fill=col)

def save(im,name):
    im=im.resize((512,512),Image.LANCZOS); im.save(f'/mnt/project-files/design/shop/{name}.png')

# ---------- Auto-roll: gacha capsule + circular arrows ----------
im=base(LILAC)
L=Image.new('RGBA',(S,S),(0,0,0,0)); d=ImageDraw.Draw(L)
cx,cy=1024,1060
# arrows ring
R=600; W=110
for start in (200, 20):
    d.arc([cx-R,cy-R,cx+R,cy+R],start=start,end=start+140,fill=CREAM,width=W)
    a=math.radians(start+140); hx=cx+R*math.cos(a); hy=cy+R*math.sin(a)
    t=a+math.pi/2  # tangent direction
    nx,ny=math.cos(a),math.sin(a)
    tip=(hx+math.cos(t)*150, hy+math.sin(t)*150)
    d.polygon([tip,(hx+nx*140,hy+ny*140),(hx-nx*140,hy-ny*140)],fill=CREAM)
# capsule: an upright gacha pill with a star inside
w,h=270,320
d.rounded_rectangle([cx-w,cy-h,cx+w,cy+h],radius=w,fill=CREAM)
d.pieslice([cx-w,cy-h,cx+w,cy-h+2*w],180,360,fill=BERRY)
d.rectangle([cx-w,cy-h+w,cx+w,cy],fill=BERRY)
d.rectangle([cx-w,cy-26,cx+w,cy+26],fill=shade(BERRY,0.8))
d.rounded_rectangle([cx-w,cy-h,cx+w,cy+h],radius=w,outline=COCOA,width=30)
st=[]
for k in range(10):
    ang=-math.pi/2+k*math.pi/5; rr=130 if k%2==0 else 58
    st.append((cx+rr*math.cos(ang),cy+140+rr*math.sin(ang)))
d.polygon(st,fill=SUN,outline=COCOA,width=18)
d.ellipse([cx-140,cy-270,cx-60,cy-160],fill=(255,255,255,210))
im=sticker(im,L)
d=ImageDraw.Draw(im); sparkle(d,1560,430,120); sparkle(d,470,1590,90)
save(im,'icon_autoroll')

# ---------- Starter pack: gift box with paw + sprout ----------
im=base(LEAF)
L=Image.new('RGBA',(S,S),(0,0,0,0)); d=ImageDraw.Draw(L)
bx0,bx1,by0,by1=560,1488,880,1600
d.rounded_rectangle([bx0,by0,bx1,by1],radius=90,fill=SUN,outline=COCOA,width=30)
d.rounded_rectangle([bx0-70,by0-170,bx1+70,by0+40],radius=80,fill=shade(SUN,1.03),outline=COCOA,width=30)
d.rectangle([cx-80,by0-170+15,cx+80,by1-15],fill=BERRY)
d.line([cx-80,by0-155,cx-80,by1-15],fill=COCOA,width=0)
# bow
for s in (-1,1):
    d.ellipse([cx+s*40-(170 if s>0 else 0)- (0 if s>0 else 170) + (0 if s>0 else 0), by0-420, cx+s*40+(170 if s>0 else 0)+(0 if s>0 else 0), by0-160],fill=BERRY,outline=COCOA,width=28) if False else None
d.ellipse([cx-360,by0-430,cx-40,by0-170],fill=BERRY,outline=COCOA,width=28)
d.ellipse([cx+40,by0-430,cx+360,by0-170],fill=BERRY,outline=COCOA,width=28)
d.ellipse([cx-110,by0-300,cx+110,by0-120],fill=shade(BERRY,0.9),outline=COCOA,width=28)
# paw prints on front: one in each panel, like little footsteps
def paw(px,py,k,tilt):
    c,sn=math.cos(tilt),math.sin(tilt)
    def at(ox,oy): return (px+ (ox*c-oy*sn)*k, py+(ox*sn+oy*c)*k)
    x,y=at(0,40); d.ellipse([x-95*k,y-78*k,x+95*k,y+78*k],fill=CREAM)
    for (ox,oy,r) in ((-118,-62,40),(-46,-128,42),(46,-128,42),(118,-62,40)):
        x,y=at(ox,oy); d.ellipse([x-r*k,y-r*k,x+r*k,y+r*k],fill=CREAM)
paw(760,1370,1.0,-0.18)
paw(1290,1130,1.0,0.18)
im=sticker(im,L)
d=ImageDraw.Draw(im); sparkle(d,1600,520,120); sparkle(d,430,600,85); sparkle(d,1620,1640,70)
save(im,'icon_starterpack')

# ---------- VIP: gold crown + VIP ribbon ----------
im=base(SKY)
L=Image.new('RGBA',(S,S),(0,0,0,0)); d=ImageDraw.Draw(L)
GOLD=(255,206,84)
x0,x1,yb,yt=500,1548,1250,640
pts=[(x0,yb),(x0-20,yt+40),(x0+230,yt+300),(cx,yt-80),(x1-230,yt+300),(x1+20,yt+40),(x1,yb)]
d.polygon(pts,fill=GOLD,outline=COCOA,width=30)
d.line(pts+[pts[0]],fill=COCOA,width=30,joint='curve')
for (x,y,c) in ((x0-20,yt+40,BERRY),(cx,yt-80,SKY),(x1+20,yt+40,LEAF)):
    d.ellipse([x-85,y-85,x+85,y+85],fill=c,outline=COCOA,width=26)
d.rounded_rectangle([x0-10,yb-120,x1+10,yb+60],radius=60,fill=shade(GOLD,0.9),outline=COCOA,width=30)
for x in (x0+170,cx,x1-170):
    d.ellipse([x-55,yb-85,x+55,yb+25],fill=CREAM,outline=COCOA,width=20)
# ribbon with VIP
ry=1450
d.rounded_rectangle([520,ry,1528,ry+300],radius=150,fill=BERRY,outline=COCOA,width=30)
F2=ImageFont.truetype('/tmp/fonts/Fredoka.ttf',250)
try: F2.set_variation_by_name('Bold')
except Exception: pass
d.text((cx,ry+150),"VIP",font=F2,fill=CREAM,anchor='mm',stroke_width=14,stroke_fill=COCOA)
im=sticker(im,L)
d=ImageDraw.Draw(im); sparkle(d,1610,470,120); sparkle(d,420,520,90); sparkle(d,1650,1300,70)
save(im,'icon_vip')
