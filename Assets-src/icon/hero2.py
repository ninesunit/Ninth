from PIL import Image
W,H=26,30
def blank(): return [['.']*W for _ in range(H)]
def put(g,x,y,c):
    if 0<=x<W and 0<=y<H: g[y][x]=c
def rect(g,x0,y0,x1,y1,c):
    for y in range(y0,y1+1):
        for x in range(x0,x1+1): put(g,x,y,c)
def rows(g, spans, c):
    for x0,x1,y in spans: rect(g,x0,y,x1,y,c)
OX=1  # shift right by 1 for room
def base():
    g=blank()
    head=[(8,17,4),(7,18,5),(6,19,6),(6,19,7),(6,19,8),(6,19,9),(6,19,10),(6,19,11),(7,18,12),(8,17,13)]
    rows(g,head,'s')
    for y in range(6,12): put(g,19,y,'S')
    put(g,18,12,'S'); put(g,17,13,'S')
    # eyes 2x2
    rect(g,9,9,10,10,'e'); rect(g,15,9,16,10,'e')
    put(g,9,9,'w'); put(g,15,9,'w')
    put(g,8,11,'r'); put(g,17,11,'r')     # blush
    put(g,12,12,'m'); put(g,13,12,'m')
    rect(g,11,14,14,14,'S')               # neck
    # hoodie torso x9..16, rows 15..21
    rect(g,9,15,16,21,'c'); rect(g,15,16,16,21,'C')
    rect(g,10,15,15,15,'t')                # collar trim
    for y in range(16,21): put(g,12,y,'z')  # zipper
    rect(g,9,21,16,21,'t')                 # hem
    # arms (gap column 8 & 17 left empty -> outline)
    rect(g,6,16,7,20,'c'); rect(g,18,16,19,20,'C')
    rect(g,6,21,7,21,'s'); rect(g,18,21,19,21,'S')
    # legs with gap at 12-13
    rect(g,9,22,11,25,'p'); rect(g,14,22,16,25,'P')
    rect(g,8,26,11,26,'b'); rect(g,14,26,17,26,'B')
    put(g,9,26,'l')
    return g
HAIR={
 'short':[(8,17,3),(6,19,4),(5,20,5),(5,9,6),(16,20,6),(5,7,7),(18,20,7),(5,6,8),(19,20,8)],
 'spiky':[(7,7,1),(11,11,1),(15,15,1),(18,18,2),(6,19,2),(5,20,3),(5,20,4),(5,20,5),(5,10,6),(14,20,6),(5,7,7),(18,20,7),(5,6,8),(19,20,8)],
 'long':[(8,17,3),(6,19,4),(5,20,5),(5,9,6),(16,20,6),(5,7,7),(18,20,7)]+[(5,6,y) for y in range(8,13)]+[(19,20,y) for y in range(8,13)]+[(5,7,13),(18,20,13),(6,7,14),(18,19,14)],
 'bun':[(11,14,0),(10,15,1),(11,14,2),(8,17,3),(6,19,4),(5,20,5),(5,9,6),(16,20,6),(5,6,7),(19,20,7)],
 'cap':[(7,18,2),(6,19,3),(6,19,4),(5,23,5)],
}
def hair(g,style):
    spans=HAIR[style]
    c='h'
    for x0,x1,y in spans:
        for x in range(x0,x1+1):
            put(g,x,y,'q' if style=='cap' else ('H' if x>=16 else 'h'))
    if style!='cap':
        # highlight streak
        top=min(y for _,_,y in spans)
        for x in range(8,11): put(g,x,top+1,'L')
    else:
        rect(g,19,5,23,5,'Q')
        rect(g,5,6,6,8,'h'); rect(g,19,6,20,8,'H')
    return g
ACC={}
def headphones(g):
    rows(g,[(7,18,2),(6,7,3),(18,19,3),(5,6,4),(19,20,4)],'d')
    rect(g,4,7,5,10,'d'); rect(g,20,7,21,10,'d'); put(g,4,8,'D'); put(g,21,8,'D')
def crown(g):
    rows(g,[(9,16,1)],'g'); put(g,9,0,'g'); put(g,12,0,'g'); put(g,13,0,'g'); put(g,16,0,'g'); put(g,12,1,'G'); put(g,13,1,'G')
def glasses(g):
    rect(g,8,8,11,11,'x'); rect(g,14,8,17,11,'x'); rect(g,9,9,10,10,'e'); rect(g,15,9,16,10,'e'); put(g,9,9,'w'); put(g,15,9,'w'); rect(g,12,9,13,9,'x')
def scarf(g):
    rect(g,9,14,16,15,'f'); rect(g,15,16,16,18,'F')
def dumbbell(g):
    rect(g,20,19,24,19,'k'); rect(g,20,18,20,20,'k'); rect(g,24,18,24,20,'k'); rect(g,19,18,19,20,'K'); rect(g,25,18,25,20,'K')
def book(g):
    rect(g,1,18,5,22,'v'); rect(g,2,19,4,21,'V')
def cape(g):
    # behind: only fill empty cells
    for y in range(15,28):
        for x in range(5,21):
            if g[y][x]=='.' and (abs(x-12.5) < 6+ (y-15)*0.35): g[y][x]='a' if x<13 else 'A'
def guitar(g):
    pts=[(21,14),(22,13),(23,12),(24,11)]
    for x,y in pts: put(g,x,y,'n')
    put(g,25,10,'N'); put(g,25,11,'N')
    for y in range(15,23):
        for x in range(17,23):
            if g[y][x]=='.' and ((x-20)**2/6+(y-19)**2/12)<1.2: g[y][x]='u'
    put(g,20,19,'U')

def outline(g):
    out=[row[:] for row in g]
    for y in range(H):
        for x in range(W):
            if g[y][x]=='.':
                for dx,dy in ((1,0),(-1,0),(0,1),(0,-1)):
                    xx,yy=x+dx,y+dy
                    if 0<=xx<W and 0<=yy<H and g[yy][xx] not in '.':
                        out[y][x]='o'; break
    return out
PAL={'o':(35,26,46),'e':(35,26,46),'w':(255,255,255),'m':(168,58,85),'r':(246,179,196),
     's':(246,200,160),'S':(214,160,120),'c':(95,149,224),'C':(60,75,145),'t':(255,217,125),'z':(207,198,226),
     'p':(58,46,74),'P':(35,26,46),'b':(154,100,64),'B':(95,59,44),'l':(224,170,110),
     'h':(58,46,74),'H':(35,26,46),'L':(125,118,149),'q':(232,113,143),'Q':(168,58,85),
     'd':(35,26,46),'D':(232,113,143),'g':(244,194,79),'G':(255,241,168),'x':(35,26,46),
     'f':(224,82,94),'F':(168,58,85),'k':(125,118,149),'K':(58,46,74),'v':(155,127,214),'V':(255,244,224),
     'a':(224,82,94),'A':(168,58,85),'n':(154,100,64),'N':(35,26,46),'u':(246,160,90),'U':(35,26,46)}
def render(g,scale=8):
    im=Image.new('RGBA',(W*scale,H*scale),(0,0,0,0))
    for y in range(H):
        for x in range(W):
            c=g[y][x]
            if c!='.':
                im.paste(PAL[c]+(255,),(x*scale,y*scale,(x+1)*scale,(y+1)*scale))
    return im
variants=[('short',[]),('spiky',[headphones]),('long',[glasses,book]),('bun',[scarf,dumbbell]),('cap',[]),('spiky',[cape,crown,dumbbell]),('short',[guitar,headphones])]
sheet=Image.new('RGBA',(len(variants)*(W*8+8),H*8),(27,20,36,255))
for i,(st,acc) in enumerate(variants):
    g=base()
    if cape in acc: cape(g)
    hair(g,st)
    for a in acc:
        if a is not cape: a(g)
    g=outline(g)
    sheet.alpha_composite(render(g),(i*(W*8+8),0))
sheet.save('preview2.png'); print('ok')
