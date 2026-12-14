from PIL import Image
W,H=26,30
def blank(): return [['.']*W for _ in range(H)]
def put(g,x,y,c):
    if 0<=x<W and 0<=y<H: g[y][x]=c
def rect(g,x0,y0,x1,y1,c):
    for y in range(y0,y1+1):
        for x in range(x0,x1+1): put(g,x,y,c)
def spans(g,ss,c):
    for x0,x1,y in ss: rect(g,x0,y,x1,y,c)

def back_hair(g,style):
    if style=='long':
        for y in range(6,21):
            w=0 if y<18 else (y-17)
            rect(g,5+w,y,20-w,y,'H')
    if style=='ponytail':
        spans(g,[(19,21,5),(20,22,6),(20,22,7)]+[(21,23,y) for y in range(8,15)]+[(21,22,15),(21,22,16),(22,22,17)],'H')
    if style=='twintails':
        for y in range(6,19):
            w=1 if y>15 else 0
            rect(g,2+w,y,4,y,'h'); rect(g,21,y,23-w,y,'H')
        put(g,4,6,'k2'[0]); put(g,21,6,'k')
    if style=='spacebuns':
        spans(g,[(6,9,0),(5,10,1),(5,10,2),(6,9,3)],'h'); spans(g,[(16,19,0),(15,20,1),(15,20,2),(16,19,3)],'H')

def body(g,top):
    head=[(8,17,4),(7,18,5),(6,19,6),(6,19,7),(6,19,8),(6,19,9),(6,19,10),(6,19,11),(7,18,12),(9,16,13)]
    spans(g,head,'s')
    for y in range(6,12): put(g,19,y,'S')
    put(g,18,12,'S'); put(g,16,13,'S')
    # eyes 2x3 with lashes
    rect(g,9,8,10,10,'e'); rect(g,15,8,16,10,'e')
    put(g,9,8,'w'); put(g,15,8,'w'); put(g,10,10,'i'); put(g,16,10,'i')
    put(g,8,8,'e'); put(g,17,8,'e')       # lashes
    put(g,8,11,'r'); put(g,17,11,'r')
    put(g,12,12,'m'); put(g,13,12,'m')
    rect(g,11,14,14,14,'S')
    if top=='dress':
        rect(g,9,15,16,19,'c'); rect(g,15,16,16,19,'C'); rect(g,10,15,15,15,'t')
        put(g,12,17,'t'); put(g,13,17,'t')
        spans(g,[(9,16,20),(8,17,21),(8,17,22),(7,18,23)],'c')
        for y in range(20,24): put(g,17 if y<23 else 18,y,'C'); put(g,16,y,'C')
        rect(g,7,23,18,23,'t')
        rect(g,6,16,7,19,'c'); rect(g,18,16,19,19,'C'); rect(g,6,20,7,20,'s'); rect(g,18,20,19,20,'S')
        rect(g,10,24,11,25,'p'); rect(g,14,24,15,25,'P')
        rect(g,9,26,11,26,'b'); rect(g,14,26,16,26,'B'); put(g,10,26,'l')
    else:
        rect(g,9,15,16,21,'c'); rect(g,15,16,16,21,'C')
        if top=='jacket':
            rect(g,11,15,14,21,'z'); put(g,12,17,'t'); put(g,13,17,'t')
        else:
            rect(g,10,15,15,15,'t')
            for y in range(16,21): put(g,12,y,'z')
        rect(g,9,21,16,21,'t')
        rect(g,6,16,7,20,'c'); rect(g,18,16,19,20,'C'); rect(g,6,21,7,21,'s'); rect(g,18,21,19,21,'S')
        rect(g,9,22,11,25,'p'); rect(g,14,22,16,25,'P')
        rect(g,8,26,11,26,'b'); rect(g,14,26,17,26,'B'); put(g,9,26,'l')

FRONT={
 'long':[(8,17,2),(6,19,3),(5,20,4),(5,20,5),(5,13,6),(17,20,6),(5,8,7),(18,20,7)]+[(5,6,y) for y in range(8,15)]+[(19,20,y) for y in range(8,15)],
 'bob':[(8,17,2),(6,19,3),(5,20,4),(5,20,5),(5,13,6),(17,20,6),(5,8,7),(18,20,7)]+[(4,7,y) for y in range(8,13)]+[(18,21,y) for y in range(8,13)]+[(5,7,13),(18,20,13)],
 'ponytail':[(8,17,2),(6,19,3),(5,20,4),(5,20,5),(5,11,6),(17,20,6),(5,7,7),(19,20,7),(5,6,8),(19,20,8),(5,5,9),(20,20,9)],
 'twintails':[(8,17,2),(6,19,3),(5,20,4),(5,20,5),(5,12,6),(16,20,6),(5,7,7),(18,20,7),(5,6,8),(19,20,8)],
 'spacebuns':[(8,17,3),(6,19,4),(5,20,5),(5,12,6),(16,20,6),(5,7,7),(18,20,7),(5,6,8),(19,20,8)],
 'pixie':[(8,17,3),(6,19,4),(5,20,5),(5,11,6),(15,20,6),(5,7,7),(19,20,7),(5,5,8),(20,20,8)],
}
def front_hair(g,style):
    for x0,x1,y in FRONT[style]:
        for x in range(x0,x1+1): put(g,x,y,'H' if x>=16 else 'h')
    top=min(y for _,_,y in FRONT[style])
    for x in range(8,11): put(g,x,top+1,'L')
    put(g,11,top+2,'L')

def star(g):    # star hair clip
    put(g,18,3,'g'); put(g,17,4,'g'); put(g,18,4,'G'); put(g,19,4,'g'); put(g,18,5,'g')
def headphones(g):
    spans(g,[(7,18,1),(6,7,2),(18,19,2),(5,6,3),(19,20,3)],'d')
    rect(g,3,7,4,10,'D'); rect(g,21,7,22,10,'D')
def glasses(g):
    rect(g,8,7,11,11,'x'); rect(g,14,7,17,11,'x'); rect(g,9,8,10,10,'e'); rect(g,15,8,16,10,'e'); put(g,9,8,'w'); put(g,15,8,'w'); rect(g,12,9,13,9,'x')
def outline(g):
    out=[r[:] for r in g]
    for y in range(H):
        for x in range(W):
            if g[y][x]=='.':
                for dx,dy in ((1,0),(-1,0),(0,1),(0,-1)):
                    xx,yy=x+dx,y+dy
                    if 0<=xx<W and 0<=yy<H and g[yy][xx]!='.': out[y][x]='o'; break
    return out
HAIRC=[((92,64,150),(60,42,104),(155,127,214)),((35,26,46),(20,14,28),(90,80,120)),((232,113,143),(168,58,85),(246,179,196)),((244,194,79),(201,143,46),(255,241,168)),((95,149,224),(60,75,145),(159,210,245)),((207,198,226),(155,127,214),(255,255,255))]
OUT=[((155,127,214),(109,85,176)),((95,149,224),(60,75,145)),((232,113,143),(168,58,85)),((116,199,127),(63,138,92)),((58,46,74),(35,26,46)),((246,160,90),(214,118,80))]
def pal(hc,oc):
    h=HAIRC[hc]; o=OUT[oc]
    return {'o':(35,26,46),'e':(35,26,46),'w':(255,255,255),'i':(109,85,176),'m':(232,113,143),'r':(246,179,196),
     's':(246,200,160),'S':(214,160,120),'c':o[0],'C':o[1],'t':(255,217,125),'z':(255,244,224),'p':(58,46,74),'P':(35,26,46),
     'b':(95,59,44),'B':(58,36,28),'l':(154,100,64),'h':h[0],'H':h[1],'L':h[2],'g':(244,194,79),'G':(255,241,168),'d':(35,26,46),'D':(232,113,143),'x':(35,26,46),'k':(232,113,143)}
def make(style,top,acc,hc,oc):
    g=blank(); back_hair(g,style); body(g,top); front_hair(g,style)
    for a in acc: a(g)
    g=outline(g); p=pal(hc,oc)
    im=Image.new('RGBA',(W*8,H*8),(0,0,0,0))
    for y in range(H):
        for x in range(W):
            c=g[y][x]
            if c!='.': im.paste(p.get(c,(255,0,255))+(255,),(x*8,y*8,(x+1)*8,(y+1)*8))
    return im
if __name__=="__main__":
  vs=[('long','dress',[star],0,0),('bob','jacket',[headphones],1,1),('twintails','dress',[star],2,2),('ponytail','hoodie',[glasses],3,3),('spacebuns','dress',[],4,4),('pixie','jacket',[headphones],5,5)]
  sheet=Image.new('RGBA',(len(vs)*(W*8+8),H*8),(27,20,36,255))
  for i,v in enumerate(vs): sheet.alpha_composite(make(*v),(i*(W*8+8),0))
  sheet.save('preview.png'); print('ok')
