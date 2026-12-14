import nyx
from PIL import Image
S=1024; P=32
def make(dark):
    im=Image.new('RGB',(S,S))
    top,bot=((35,26,46),(60,75,145)) if dark else ((60,42,104),(232,113,143))
    for i in range(8):
        t=i/7; im.paste(tuple(int(top[k]+(bot[k]-top[k])*t) for k in range(3)),(0,i*S//8,S,(i+1)*S//8+1))
    def px(x,y,c): im.paste(c,(x*P,y*P,(x+1)*P,(y+1)*P))
    for x,y in [(2,3),(6,7),(27,9),(29,4),(4,12),(24,1),(1,18),(30,15)]: px(x,y,(255,241,168))
    for y in range(1,6):
        for x in range(25,30):
            if (x-27)**2+(y-3)**2<=5: px(x,y,(255,217,125))
    for (x,y) in [(27,2),(28,3)]: px(x,y,top if True else (0,0,0))  # crescent bite
    for x in range(32):
        px(x,28,(109,85,176)); px(x,29,(60,42,104))
        for y in range(30,32): px(x,y,(35,26,46))
    g=nyx.blank(); nyx.back_hair(g,'long'); nyx.body(g,'dress'); nyx.front_hair(g,'long'); nyx.star(g); g=nyx.outline(g)
    p=nyx.pal(0,0)
    for y in range(nyx.H):
        for x in range(nyx.W):
            c=g[y][x]
            if c!='.' and 0<=y+1<32: px(x+3,y+1,p.get(c,(255,0,255)))
    return im
make(False).save('AppIcon.png'); make(True).save('AppIcon-dark.png')
pv=Image.new('RGB',(420,210),'white'); pv.paste(make(False).resize((200,200),Image.NEAREST),(5,5)); pv.paste(make(True).resize((200,200),Image.NEAREST),(215,5)); pv.save('iconpreview.png')
