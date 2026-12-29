#!/usr/bin/env python3
"""Turns a classic Winamp 2.x skin (.wsz) into a skin for this player, in about half a second.

  import-wsz.py SKIN.wsz [--root SKINS_DIR] [--out DIR] [--id ID] [--name NAME] [--home SKIN_DIR]

The last line printed is JSON: {"ok": true, "slug", "name", "message"} or {"ok": false, "message"}.
Needs only python3 and Pillow. No network.

Every picture is cut from the archive's own sheets, one picture pixel to one original pixel; the player
enlarges them by whole screen pixels. What the player needs and no sheet has is put together from their
pieces, and each such piece says so. Sheets a skin leaves out come from the bundled omAmp Classic skin
(assets/omamp-classic.wsz), and text fonts come from an installed skin or system Liberation/DejaVu Sans.

The archive is somebody else's file: names are matched, never used as paths, sizes are capped, and
pictures are only ever decoded. A new skin is built beside the others and moved into place when it is whole,
so a bad archive leaves nothing behind, and a folder this script did not make is never replaced."""
import argparse,glob,hashlib,io,json,os,re,shutil,signal,struct,sys,tempfile,time,warnings,zipfile
try:
    from PIL import Image,ImageOps
except ImportError:
    print(json.dumps(dict(ok=False,message='Importing skins needs python-pillow. Install it and try again.')));sys.exit(1)
VERSION=13
SIZE=dict(main=(275,116),cbuttons=(136,36),shufrep=(92,85),titlebar=(302,87),posbar=(307,10),volume=(68,433),pledit=(280,186),monoster=(58,24),text=(155,18),playpaus=(42,9),numbers=(90,13),genex=(47,30))
EXTRA=('balance','gen','eqmain','eq_ex')                                        # used when they are there, never missed
# The pointers a skin may bring: MAIN, rolled up (ws), the equalizer (eq) and the playlist (p).
CURSORS=('normal','titlebar','close','min','winbut','mainmenu','songname','posbar','volbal','wsnormal','wsclose','wsmin','wswinbut','wsposbar',
 'eqnormal','eqtitle','eqclose','eqslid','pnormal','ptbar','pclose','pwinbut','psize','pvscroll','pwsnorm','pwssize')
CURSOR_ALSO=dict(volbar='volbal',mmenu='mainmenu')                              # other spellings, for skins without the usual one
LIMIT=16<<20;PIXELS=4_000_000;Image.MAX_IMAGE_PIXELS=PIXELS//2
warnings.filterwarnings('ignore',module='PIL')
HOME=os.path.expanduser('~');SKINS=HOME+'/.local/share/omamp/skins'
BUNDLED=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),'assets','omamp-classic.wsz')
STOCK=next((p for p in(os.environ.get('OMAMP_BASE_WSZ',''),os.environ.get('WINAMP_BASE_WSZ',''),BUNDLED,SKINS+'/omamp-classic/base.wsz') if p and os.path.isfile(p)),'')
SYS_FONTS=(
    ('/usr/share/fonts/liberation/LiberationSans-Regular.ttf','/usr/share/fonts/liberation/LiberationSans-Bold.ttf','Liberation Sans'),
    ('/usr/share/fonts/TTF/DejaVuSans.ttf','/usr/share/fonts/TTF/DejaVuSans-Bold.ttf','DejaVu Sans'),
    ('/usr/share/fonts/noto/NotoSans-Regular.ttf','/usr/share/fonts/noto/NotoSans-Bold.ttf','Noto Sans'),
)
def find_fonts(home,root):
    for d in [home,root+'/omamp-classic',SKINS+'/omamp-classic']+sorted(glob.glob(root+'/wsz-*')):
        if d and os.path.isfile(d+'/regular.ttf') and os.path.isfile(d+'/bold.ttf'):
            fam='Liberation Sans'
            try:fam=str(json.load(open(d+'/skin.json')).get('font') or fam)
            except Exception:pass
            return (d+'/regular.ttf',d+'/bold.ttf',fam,d)
    for reg,bold,fam in SYS_FONTS:
        if os.path.isfile(reg) and os.path.isfile(bold):
            return (reg,bold,fam,'')
    return None
class Refused(Exception):
    """Something to tell the person who dropped the file."""
# ---------------------------------------------------------------- the archive
def runs(raw):
    """An 8-bit run-length bitmap, read as far as it goes: many files of 1999 stop short of their last row."""
    at=int.from_bytes(raw[10:14],'little');head=int.from_bytes(raw[14:18],'little')
    w,h=(int.from_bytes(raw[k:k+4],'little',signed=True) for k in(18,22));bits=int.from_bytes(raw[28:30],'little');packed=int.from_bytes(raw[30:34],'little')
    if raw[:2]!=b'BM' or head<40 or bits!=8 or packed!=1 or w<1 or h<1 or w*h>PIXELS:raise ValueError('not a bitmap this can read')
    many=min(int.from_bytes(raw[46:50],'little') or 256,256);tint=raw[14+head:14+head+4*many];tint+=bytes(1024-len(tint))
    rows=bytearray(w*h);x=y=0;i=at
    def put(line):
        nonlocal x
        if y<h:rows[y*w+x:y*w+min(w,x+len(line))]=line[:max(0,w-x)]
        x+=len(line)
    while i+1<len(raw) and y<h:
        n,v=raw[i],raw[i+1];i+=2
        if n:put(bytes((v,))*n)
        elif v==0:x=0;y+=1
        elif v==1:break
        elif v==2:
            if i+1>=len(raw):break
            x+=raw[i];y+=raw[i+1];i+=2
        else:put(raw[i:i+v]);i+=v+(v&1)
        x=min(x,w)
    im=Image.frombytes('P',(w,h),bytes(rows)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    im.putpalette(b''.join(tint[k+2:k+3]+tint[k+1:k+2]+tint[k:k+1] for k in range(0,1024,4)));return im.convert('RGB')
def decode(raw):
    """Pillow first; our own reader for the run-length files it refuses."""
    try:im=Image.open(io.BytesIO(raw),formats=('BMP','PNG'));im.load();return im.convert('RGB')
    except Exception:return runs(raw)
def unzip(path):
    """The files we know, by lower-case base name, wherever they lie in the archive."""
    base=os.path.basename(path);out={}
    if path.lower().endswith('.wal'):raise Refused(f'{base} is a Winamp 3 (modern) skin. Only classic .wsz skins fit this player.')
    if not os.path.isfile(path):raise Refused(f'{base} is not a file.')
    if os.path.getsize(path)>LIMIT:raise Refused(f'{base} is larger than 16 MB. A classic skin is far smaller.')
    try:z=zipfile.ZipFile(path)
    except(OSError,zipfile.BadZipFile,ValueError):raise Refused(f'{base} is not a Winamp skin, or the download is damaged.')
    with z:
        names=z.infolist()
        if len(names)>4000:raise Refused(f'{base} holds too many files for a skin.')
        modern=any(i.filename.replace('\\','/').rsplit('/',1)[-1].lower()=='skin.xml' for i in names);room=4*LIMIT
        for i in names:
            n=i.filename.replace('\\','/').rsplit('/',1)[-1].lower();b,_,e=n.rpartition('.')
            if e=='cur' and(b in CURSORS or b in CURSOR_ALSO) and not i.is_dir():
                # Only ornaments: one that is damaged or far too large is left out, and the skin still goes on.
                if 'cur/'+b not in out and i.file_size<=1<<20 and room>i.file_size:
                    try:out['cur/'+b]=z.read(i);room-=i.file_size
                    except Exception:pass
                continue
            if i.is_dir() or not((b in SIZE or b in EXTRA or b=='nums_ex') and e in('bmp','png') or n in('pledit.txt','viscolor.txt')):continue
            k=n if e=='txt' else('numbers' if b=='nums_ex' else b)
            if k in out:continue
            room-=i.file_size
            if i.file_size>LIMIT or room<0:raise Refused(f'{n} in {base} is too large for a skin picture.')
            try:out[k]=z.read(i)
            except Exception:raise Refused(f'{base} is damaged: {n} cannot be read. Try downloading it again.')
    if 'main' not in out:raise Refused(f'{base} is a Winamp 3 (modern) skin. Only classic .wsz skins fit this player.' if modern else f'{base} has no main.bmp, so it is not a classic Winamp skin.')
    return out
def pointer(raw):
    """One Windows pointer (.cur): the picture with its see-through parts, and the pixel that points."""
    zero,kind,many=struct.unpack_from('<HHH',raw)
    if zero or kind not in(1,2) or not many:raise ValueError('not a pointer')
    found=[]
    for k in range(min(many,64)):
        w,h,_,_,hx,hy,size,at=struct.unpack_from('<BBBBHHII',raw,6+16*k);w,h=w or 256,h or 256
        depth=32 if raw[at:at+4]==b'\x89PNG' else int.from_bytes(raw[at+14:at+16],'little')
        # 32 by 32 is what the program showed; else the largest that is still a pointer; the most colors of that.
        found.append((w==h==32,w*h if max(w,h)<=64 else -w*h,depth,-k,hx if kind==2 else 0,hy if kind==2 else 0,at,size))
    *_,hx,hy,at,size=max(found);d=raw[at:at+size]
    if d[:4]==b'\x89PNG':im=Image.open(io.BytesIO(d),formats=('PNG',));im.load();im=im.convert('RGBA')
    else:
        head,w,h2,_,bits,packed,_,_,_,used=struct.unpack_from('<IiiHHIIiiI',d);h=abs(h2)//2
        if head<40 or packed or bits not in(1,4,8,16,24,32) or not(0<w<=256 and 0<h<=256):raise ValueError('a kind of pointer this cannot read')
        many=min(used or 1<<bits,1<<bits) if bits<=8 else 0;tint=[tuple(d[head+4*k:head+4*k+3][::-1]) for k in range(many)]
        line=(w*bits+31)//32*4;hole=(w+31)//32*4;at=head+4*(used if bits>8 else many);cut=at+line*h
        if len(d)<cut:raise ValueError('the pointer stops short')
        d+=bytes(max(0,cut+hole*h-len(d)));px=[];alpha=False
        for y in range(h):
            r=d[at+line*(h-1-y):];m=d[cut+hole*(h-1-y):]
            for x in range(w):
                a=0
                if bits<=8:
                    v=(r[x*bits//8]>>(8-bits-x*bits%8))&((1<<bits)-1);c=tint[v] if v<len(tint) else(0,0,0)
                elif bits==16:v=int.from_bytes(r[2*x:2*x+2],'little');c=tuple((v>>k&31)*255//31 for k in(10,5,0))
                else:
                    n=bits//8;c=(r[n*x+2],r[n*x+1],r[n*x])
                    if n==4:a=r[4*x+3];alpha=alpha or a>0
                px.append((c,a,m[x//8]>>(7-x%8)&1))
        # A picture with its own transparency needs no mask. With a mask, a hole that still has a
        # color turned the screen's colors round; that cannot be drawn, so it takes black.
        im=Image.new('RGBA',(w,h));im.putdata([c+(a,) if alpha else(0,0,0,0) if hole and max(c)<8 else(0,0,0,255) if hole else c+(255,) for c,a,hole in px])
    if max(im.size)>64:k=64/max(im.size);hx,hy=int(hx*k),int(hy*k);im=im.resize((max(1,round(im.width*k)),max(1,round(im.height*k))),0)
    # Some skins ship a speck of a few dots, and the hand would lose it.
    if sum(im.getchannel('A').histogram()[96:])<16:raise ValueError('an empty pointer')
    return im,min(hx,im.width-1),min(hy,im.height-1)
def moving(raw):
    """A pointer that moves (RIFF ACON, often under a .cur name): its frames, and [frame, milliseconds] for each step."""
    frames,rate,seq,head=[],None,None,None
    def walk(at,end):
        nonlocal rate,seq,head
        while at+8<=end:
            tag=raw[at:at+4];size=int.from_bytes(raw[at+4:at+8],'little');b=raw[at+8:min(end,at+8+size)]
            if tag==b'LIST':walk(at+12,min(end,at+8+size))
            elif tag==b'anih':head=struct.unpack_from('<9I',b)
            elif tag==b'rate':rate=struct.unpack(f'<{len(b)//4}I',b[:len(b)//4*4])
            elif tag==b'seq ':seq=struct.unpack(f'<{len(b)//4}I',b[:len(b)//4*4])
            elif tag==b'icon' and len(frames)<128:frames.append(pointer(b))
            at+=8+size+(size&1)
    walk(12,len(raw))
    if not frames or not head:raise ValueError('no frames')
    order=list(seq or range(len(frames)))[:256];steps=[]
    for k,f in enumerate(order):
        if f>=len(frames):continue
        # In sixtieths of a second.
        ms=round((rate[k] if rate and k<len(rate) else head[7] or 6)*1000/60);steps.append([f,max(33,min(10000,ms))])
    return frames,steps
def pointers(files,N):
    """Every pointer the skin itself brings, as art/c-NAME.png. A moving one is a strip of its frames."""
    out={}
    for n in CURSORS:
        for b in[n]+[a for a,to in CURSOR_ALSO.items() if to==n]:
            raw=files.get('cur/'+b)
            if not raw:continue
            try:
                if raw[:4]==b'RIFF' and raw[8:12]==b'ACON':frames,steps=moving(raw)
                else:frames,steps=[pointer(raw)],[]
                w,h=max(f[0].width for f in frames),max(f[0].height for f in frames);sheet=Image.new('RGBA',(w*len(frames),h))
                for k,(im,_,_) in enumerate(frames):sheet.paste(im,(k*w,0))
                sheet.save(f'{N}/c-{n}.png');out[n]=[frames[0][1],frames[0][2],w,h]+([steps] if len(steps)>1 and len(frames)>1 else []);break
            except Exception as e:print(f'{b}.cur: {e}')
    return out
class Sheets:
    def __init__(s,path):
        mine=unzip(path);s.files=mine
        if not STOCK:raise Refused('The stock Winamp Classic skin is not installed here, and other skins borrow from it.')
        stock=mine if os.path.realpath(path)==os.path.realpath(STOCK) else unzip(STOCK);s.im,s.borrowed,s.raw_size={},[],{}
        s.stock_list=mine.get('pledit',stock['pledit'])==stock['pledit']
        for k,(w,h) in SIZE.items():
            im=None
            if k in mine:
                try:im=decode(mine[k])
                except Exception as e:
                    if k=='main':raise Refused(f'{os.path.basename(path)} is damaged: main.bmp is not a picture.')
                    print(f'{k}: {e}')
                if im:s.raw_size[k]=im.size
                # Some skins crop the parts nobody sees. Too small to hold a sprite we need is another matter.
                if im and (im.width<w or im.height<h):
                    if k=='main':
                        big=decode(stock[k]);big.paste(im,(0,0));s.borrowed.append('main (part)');im=big
                    elif k=='volume' and im.height>=418 or k=='posbar' and im.width>=248 or k=='titlebar' and im.width>=302 and im.height>=14 or k=='pledit' and im.width>=275 and im.height>=110:
                        big=decode(stock[k]);big.paste(im,(0,0));s.borrowed.append(k+' (part)');im=big
                    else:im=None
            if im is None:im=None if k=='genex' and 'genex' not in mine else decode(stock[k]);s.borrowed.append(k)
            s.im[k]=im
        for k in EXTRA:
            try:s.im[k]=decode(mine[k]) if k in mine else None
            except Exception:s.im[k]=None
        s.stock_eq={}
        for k in('eqmain','eq_ex'):
            try:s.stock_eq[k]=decode(stock[k])
            except Exception:s.stock_eq[k]=None
        T=lambda n:(mine.get(n) or stock[n]).decode('latin-1')
        s.txt={k.lower():'#'+v.lower() for k,v in re.findall(r'^\s*(\w+)\s*=\s*#?([0-9a-fA-F]{6})\b',T('pledit.txt'),re.M)}
        for k,v in dict(normal='#00ff00',current='#ffffff',normalbg='#000000',selectedbg='#0000c6').items():s.txt.setdefault(k,v)
        s.vis=['#%02x%02x%02x'%tuple(min(255,int(x)) for x in m) for m in re.findall(r'^\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)',T('viscolor.txt'),re.M)]
        if len(s.vis)<24:s.vis=['#%02x%02x%02x'%tuple(map(int,m)) for m in re.findall(r'^\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)',stock['viscolor.txt'].decode('latin-1'),re.M)]
    def cut(s,sheet,x,y,w,h):return s.im[sheet].crop((x,y,x+w,y+h)).convert('RGBA')
    def at(s,sheet,x,y):return '#%02x%02x%02x'%s.im[sheet].getpixel((x,y))
# ---------------------------------------------------------------- colors and small tools
rgb=lambda c:tuple(int(c[i:i+2],16) for i in(1,3,5));hexa=lambda t:'#%02x%02x%02x'%tuple(round(v) for v in t[:3])
def lum(c):
    f=lambda v:v/12.92 if v<=.04045 else((v+.055)/1.055)**2.4
    r,g,b=[f(v/255) for v in rgb(c)];return .2126*r+.7152*g+.0722*b
def ratio(a,b):x,y=sorted((lum(a),lum(b)));return(y+.05)/(x+.05)
mix=lambda a,b,k:hexa([p+(q-p)*k for p,q in zip(rgb(a),rgb(b))])
def readable(ink,on,want=4.5):
    """The ink itself when it can be read on every ground, else the nearest step towards white or black that can."""
    worst=lambda c:min(ratio(c,b) for b in on)
    if worst(ink)>=want:return ink
    ways=[next((mix(ink,e,k/40) for k in range(1,41) if worst(mix(ink,e,k/40))>=want),None) for e in('#ffffff','#000000')]
    ways=[w for w in ways if w];d=lambda w:sum(abs(a-b) for a,b in zip(rgb(w),rgb(ink)))
    return min(ways,key=d) if ways else max(('#ffffff','#000000'),key=worst)
new=lambda w,h,c=(0,0,0,0):Image.new('RGBA',(w,h),c)
def paste(im,bit,x,y):im.alpha_composite(bit,(x,y));return im
def join(*bits):
    o=new(sum(b.width for b in bits),max(b.height for b in bits));x=0
    for b in bits:o.paste(b,(x,0));x+=b.width
    return o
def stack(*bits):
    o=new(bits[0].width,sum(b.height for b in bits));y=0
    for b in bits:o.paste(b,(0,y));y+=b.height
    return o
flip=lambda b:b.transpose(Image.FLIP_LEFT_RIGHT);turn=lambda b:b.transpose(Image.FLIP_TOP_BOTTOM)
def columns(im,xs):
    """The same picture with only these columns, in order: a strip made shorter without squeezing a pixel."""
    o=new(len(xs),im.height)
    for i,x in enumerate(xs):o.paste(im.crop((x,0,x+1,im.height)),(i,0))
    return o
def loose(im,near=26,ground=None):
    """The figure without its ground: what touches the edge and looks like the edge is cleared."""
    im=im.copy();p=im.load();w,h=im.size;edge=[(x,y) for x in range(w) for y in(0,h-1)]+[(x,y) for y in range(h) for x in(0,w-1)]
    g=ground or p[0,0][:3];like=lambda c:max(abs(a-b) for a,b in zip(c,g))<=near;todo=[e for e in edge if like(p[e][:3])];seen=set(todo)
    while todo:
        x,y=todo.pop();p[x,y]=(0,0,0,0)
        for q in((x+1,y),(x-1,y),(x,y+1),(x,y-1)):
            if 0<=q[0]<w and 0<=q[1]<h and q not in seen and like(p[q][:3]):seen.add(q);todo.append(q)
    return im
def nine(im,t,r,b,l,w,h):
    """A small nine-slice, middle stretched: a face at another size with its corners and edges untouched."""
    o=new(w,h);X=((0,l,0,l),(l,im.width-r,l,w-r),(im.width-r,im.width,w-r,w));Y=((0,t,0,t),(t,im.height-b,t,h-b),(im.height-b,im.height,h-b,h))
    for a,c,x,z in X:
        for d,e,y,v in Y:
            if c>a and e>d and z>x and v>y:o.paste(im.crop((a,d,c,e)).resize((z-x,v-y),Image.NEAREST),(x,y))
    return o
LET={**{c:(i*5,0) for i,c in enumerate('ABCDEFGHIJKLMNOPQRSTUVWXYZ')},**{c:(i*5,6) for i,c in enumerate('0123456789')}}
def cut(S,O):
    """Writes the art into O. Returns the inks and grounds the palette needs."""
    os.makedirs(O,exist_ok=True);C=S.cut;save=lambda n,im,mode='a-':im.save(f'{O}/{mode}{n}.png')
    T=S.txt;flat=lambda c,w=8,h=8:new(w,h,rgb(c)+(255,))
    letter=lambda c:C('text',*LET[c],5,6)
    def ink(im,g=None):
        """The color of a letter or label: what differs most from the ground around it."""
        cs=im.convert('RGB').getcolors(4096);g=g or max(cs)[1];return hexa(max(cs,key=lambda n:sum(abs(a-b) for a,b in zip(n[1],g)))[1])
    def mask(c,colour):
        l=letter(c);p=l.load();g=S.im['text'].getpixel((150,0));k=rgb(colour)+(255,)
        for y in range(6):
            for x in range(5):p[x,y]=k if sum(abs(a-b) for a,b in zip(p[x,y][:3],g))>90 else (0,0,0,0)
        return l
    # ---- the keys: cbuttons.bmp and shufrep.bmp, as they are (exact Winamp 2.x spec)
    for n,x,w in(('prev',0,23),('play',23,23),('pause',46,23),('stop',69,23),('next',92,22)):save('t-'+n,C('cbuttons',x,0,w,18));save('t-'+n+'-down',C('cbuttons',x,18,w,18))
    save('t-eject',C('cbuttons',114,0,22,16));save('t-eject-down',C('cbuttons',114,16,22,16))
    for n,x,w in(('repeat',0,28),('shuffle',28,47)):
        for q,y in(('',0),('-down',15),('-on',30),('-on-down',45)):save('t-'+n+q,C('shufrep',x,y,w,15))
    for n,x in(('eq',0),('pl',23)):
        save('t-'+n,C('shufrep',x,61,23,12));save('t-'+n+'-down',C('shufrep',x+46,61,23,12))
        save('t-'+n+'-on',C('shufrep',x,73,23,12));save('t-'+n+'-on-down',C('shufrep',x+46,73,23,12))
    # ---- exact verbatim Winamp 2.x sheets for pixel-faithful 275x116 WinampDeck + PLEDIT modular tiling
    save('w-main',C('main',0,0,275,116))
    save('w-titlebar',C('titlebar',27,0,275,14))
    save('w-playpaus',C('playpaus',0,0,27,9))
    save('w-numbers',C('numbers',0,0,90,13))
    save('w-mono',new(27,12) if 'monoster' in S.borrowed else C('monoster',29,12,27,12))
    save('w-stereo',new(29,12) if 'monoster' in S.borrowed else C('monoster',0,0,29,12))
    save('w-volstrip',C('volume',0,0,68,420))
    # PLEDIT.BMP modular tiling sprites (exact Webamp / Winamp 2.x coordinates)
    for n,x,y,w,h in(
        ('pl-tl',0,0,25,20),('pl-top',127,0,25,20),('pl-title',26,0,100,20),('pl-tr',153,0,25,20),
        ('pl-left',0,42,12,29),('pl-right',31,42,20,29),
        ('pl-bot',179,0,25,38),('pl-bl',0,72,125,38),('pl-br',126,72,150,38),
        ('pl-close',52,42,9,9),('pl-shade',62,42,9,9),
    ):save(n,C('pledit',x,y,w,h))
    window_parts(S,save,C);eq_line=eq_parts(S,save)
    # 76x16 visualizer preview from VISCOLOR.TXT (placed at exact (24, 43) on MAIN.BMP)
    vis=new(76,16);vp=vis.load();VH=[5,11,9,13,10,7,12,14,9,6,11,13,8,10,7,12,9,5,8]
    for i,v in enumerate(VH):
        for j in range(v):
            c=rgb(S.vis[2+min(15,round((15-j)*15/15))])+(255,)
            for k in range(3):vp[i*4+k,15-j]=c
        if v<15:
            pk=rgb(S.vis[23])+(255,)
            for k in range(3):vp[i*4+k,15-v]=pk
    save('w-vis',vis)
    # One full bar, top color first: the moving spectrum shows its lower end.
    tall=new(3,16)
    for j in range(16):
        for k in range(3):tall.putpixel((k,j),rgb(S.vis[2+j])+(255,))
    save('w-bar',tall)
    dark=ink(C('shufrep',38,4,34,7));darker=ink(C('shufrep',40,20,34,6))
    # Repeat one song: the repeat key, with the "1" of text.bmp in the key's own ink (joined; the program had no such state).
    for q,y,c,d in(('',0,dark,0),('-down',15,darker,1),('-on',30,dark,0),('-on-down',45,darker,1)):save('t-repeat1'+q,paste(C('shufrep',0,y,28,15),mask('1',c),21+d,5+d))
    # A blank silver key: genex.bmp has one. Older skins lack it; then Stop, with its square covered by the face beside it.
    def blank(y):
        if S.im['genex']:return C('genex',0,15*(y>0),47,15)
        k=C('cbuttons',69,y,22,17);k.paste(k.crop((4,3,5,14)).resize((13,11),Image.NEAREST),(4,3));return k
    up,down=blank(0),blank(18);cap=4
    # Lyrics: the blank key with LYR in the letters of text.bmp (joined; there is no such key in the archive).
    for q,b,c,d in(('',up,dark,0),('-down',down,darker,1)):
        k=nine(b,cap,cap,cap,cap,23,15)
        for i,l in enumerate('LYR'):paste(k,mask(l,c),4+i*5+d,5+d)
        save('t-lyrics'+q,join(new(2,15),k))
    # ---- the seek bar and the level: posbar.bmp, volume.bmp (respect short/thumbless third-party sheets without stamping stock dark art)
    pb_h=min(10,S.raw_size.get('posbar',(307,10))[1])
    def pb_cut(x,w):
        o=new(w,10);o.paste(C('posbar',x,0,w,pb_h),(0,(10-pb_h)//2));return o
    save('seek',pb_cut(0,248));save('knob',pb_cut(248,29));save('knobdown',pb_cut(278,29))
    vol_h=S.raw_size.get('volume',(68,433))[1]
    if vol_h<429:
        save('orb',new(14,11));save('orbdown',new(14,11))
    else:
        save('orb',C('volume',15,422,14,11));save('orbdown',C('volume',0,422,14,11))
    # All 28 pictures of the level side by side: column by column the bar's own color at that level, its ends from the first and the last.
    fr=lambda i,x,w=1:C('volume',x,i*15+3,w,6);save('level',join(fr(0,0,4),*[fr(i,20+i,2) for i in range(28)],fr(27,61,5)))
    # The part not yet reached: the same groove, its color taken out and the seek bar's dark floor laid in.
    un=join(fr(0,0,4),*[fr(0,20)]*56,fr(0,61,5))
    un.paste(C('posbar',30,3,60,4).resize((61,4),Image.NEAREST),(2,1));save('levelrest',un)
    # ---- the title bar: titlebar.bmp from x 27
    bar=C('titlebar',27,0,275,14);L,R=150,110;END=112                    # END: where the left trim still runs, just before the word's own piece
    main=C('main',0,0,275,116);paste(main,bar,0,0)
    # Bare housing: on stock/flat skins cut directly from MAIN.BMP; on illustrated/photo third-party skins, build a clean subtly textured chassis from the skin's real casing perimeter so nothing tiles into chopped-up collage soup.
    band=join(main.crop((0,84,165,101)),main.crop((165,53,275,70)))
    wpix=sorted((hexa(band.getpixel((x,y))) for y in range(17) for x in range(8,267)),key=lum)
    wn=len(wpix);p10,p50,p90=lum(wpix[wn//10]),lum(wpix[wn//2]),lum(wpix[9*wn//10]);spread=p90-p10
    clean_chassis=spread>.08
    if clean_chassis:
        # Sample the real outer casing frame (left/right rails + bottom bezel) for the authentic housing colour.
        perim=sorted((hexa(main.getpixel((x,y))) for y in range(16,112) for x in(2,3,4,5,269,270,271,272)),key=lum)
        dom=perim[len(perim)//2]
        hi_c=mix(dom,'#ffffff',.18 if lum(dom)<.45 else .28)
        lo_c=mix(dom,'#000000',.28 if lum(dom)<.45 else .22)
        band_use=flat(dom,275,17);bp=band_use.load()
        for y in range(17):
            row_c=mix(dom,hi_c,.12) if y%2==0 else mix(dom,lo_c,.10)
            for x in range(4,271):
                c=mix(row_c,hi_c,.08) if (x*3+y*7)%13==0 else row_c
                bp[x,y]=rgb(c)+(255,)
        for y in range(17):
            bp[0,y]=rgb(lo_c)+(255,);bp[1,y]=rgb(hi_c)+(255,);bp[2,y]=rgb(dom)+(255,);bp[3,y]=rgb(dom)+(255,)
            bp[274,y]=rgb(lo_c)+(255,);bp[273,y]=rgb(lo_c)+(255,);bp[272,y]=rgb(dom)+(255,);bp[271,y]=rgb(dom)+(255,)
        under=stack(flat(lo_c,275,1),flat(hi_c,275,1))
        foot=stack(flat(dom,275,4),flat(hi_c,275,1),flat(lo_c,275,2))
        for y in range(7):
            foot.putpixel((0,y),rgb(lo_c)+(255,));foot.putpixel((1,y),rgb(hi_c)+(255,))
            foot.putpixel((273,y),rgb(lo_c)+(255,));foot.putpixel((274,y),rgb(lo_c)+(255,))
        light_c,shade_c=hi_c,lo_c
    else:
        dom=wpix[wn//2];band_use=band
        under=main.crop((0,14,275,16));foot=main.crop((0,109,275,116))
        light_c,shade_c=S.at('main',140,14),S.at('main',140,13)
    tall=stack(band_use,turn(band_use))
    # The housing in the middle of a wide window: the sheet's own middle, there and back again, so it repeats without a seam.
    mid=lambda b:join(*[q for _ in range(3) for q in(b.crop((L,0,L+15,b.height)),flip(b.crop((L,0,L+15,b.height))))])
    wide=lambda b,m:join(b.crop((0,0,L,b.height)),m,b.crop((275-R,0,275,b.height)))
    bar_diff=sum(abs(bar.getpixel((x,y))[k]-bar.getpixel((x+1,y))[k]) for x in range(70,111) for y in range(2,12) for k in range(3))/(41*10*3)
    if bar_diff>10 or clean_chassis:
        # Clean titlebar strip from modal row colours so no text or illustration smears when stretched.
        bg_c=hexa(max(bar.crop((18,2,238,12)).convert('RGB').getcolors(4096))[1])
        strip_t=flat(bg_c,350,14);strip_t.paste(bar.crop((0,0,18,14)),(0,0));strip_t.paste(bar.crop((238,0,275,14)),(350-37,0))
        for y in(0,1,12,13):
            rc=hexa(max(bar.crop((18,y,238,y+1)).convert('RGB').getcolors(512))[1])
            strip_t.paste(flat(rc,350-55,1),(18,y))
        title=strip_t
        crest=bar.crop((18,0,238,14)) if bar_diff>10 else bar.crop((104,0,171,14))
        save('title',crest)
    else:
        title=join(columns(bar,list(range(END))+[END-1]*(L-END+90)),bar.crop((275-R,0,275,14)))
        word=(112,163);save('title',bar.crop((word[0],0,word[1],14)))
    save('tray-t',stack(title,wide(under,mid(under)),wide(tall,mid(tall))))
    save('tray-b',stack(wide(tall,mid(tall)),wide(foot,mid(foot))))
    # The small player is 200 pixels wide: the same bar with less trim, the same housing with fewer columns.
    keep=list(range(0,24))+[round(24+i*(112-24)/50.) for i in range(50)]+list(range(112,163))+[round(163+i*(229-163)/29.) for i in range(29)]+list(range(229,275))
    even=lambda im:join(im.crop((0,0,8,im.height)),columns(im,[8+round(i*258/183) for i in range(184)]),im.crop((267,0,275,im.height)))
    small=columns(bar,keep) if not(bar_diff>10 or clean_chassis) else join(bar.crop((0,0,18,14)),strip_t.crop((18,0,18+145,14)),bar.crop((238,0,275,14)))
    save('card',stack(small,even(under),even(tall),even(foot)))
    save('cardtitle',small.crop((74,0,125,14)) if not(bar_diff>10 or clean_chassis) else (bar.crop((18,0,163,14)) if bar_diff>10 else bar.crop((104,0,171,14))))
    for n,x,y,u,v in(('min',9,0,9,9),('shade',0,18,9,18),('close',18,0,18,9)):save('w-'+n+('-key' if n=='shade' else ''),C('titlebar',x,y,9,9));save('w-'+n+'-down',C('titlebar',u,v,9,9))
    # ---- the parts of the bar on their own: metal without trim, trim without metal
    bar_src=strip_t if (bar_diff>10 or clean_chassis) else bar
    metal=lambda w,h,x=115:columns(bar_src,[x]*w).resize((w,h),Image.NEAREST) if h!=14 else columns(bar_src,[x]*w)
    if bar_diff>10 or clean_chassis:
        acc_c=T['normal'] if ratio(T['normal'],dom)>=2.5 else (T['selectedbg'] if ratio(T['selectedbg'],dom)>=2.5 else light_c)
        trim=stack(flat(mix(acc_c,'#ffffff',.25),28,1),flat(acc_c,28,2),flat(mix(acc_c,'#000000',.45),28,1),flat(bg_c,28,3))
    else:
        trim=join(bar.crop((19,4,23,11)),bar.crop((58,4,78,11)),bar.crop((110,4,114,11)))
    save('trim',trim)
    save('bar',metal(20,14));hang=stack(metal(32,16),columns(trim,[8]*32),metal(32,1));save('plate',hang)
    save('section',metal(20,14));save('mark',loose(bar.crop((5,2,15,11)),40),'')
    # ---- black screens: the song's own, with the housing cut away
    lcd=C('main',108,23,160,14);lcd=nine(lcd,2,2,2,2,24,24)
    def bevel_box(w,h,fill,tl1,br1,tl2=None,br2=None):
        im=flat(fill,w,h);p=im.load()
        for x in range(w):p[x,0]=rgb(tl1)+(255,);p[x,h-1]=rgb(br1)+(255,)
        for y in range(h):p[0,y]=rgb(tl1)+(255,);p[w-1,y]=rgb(br1)+(255,)
        p[w-1,0]=rgb(mix(tl1,br1,.5))+(255,);p[0,h-1]=rgb(mix(tl1,br1,.5))+(255,)
        if tl2 and br2:
            for x in range(1,w-1):p[x,1]=rgb(tl2)+(255,);p[x,h-2]=rgb(br2)+(255,)
            for y in range(1,h-1):p[1,y]=rgb(tl2)+(255,);p[w-2,y]=rgb(br2)+(255,)
        return im
    # The words on these screens are the playlist's. Where a skin gives its display another ground, on which they could not be read, the screen takes the playlist's; its rim stays.
    seen=hexa(lcd.getpixel((12,12)))
    if clean_chassis or ratio(T['normal'],seen)<4.5 or ratio(T['normalbg'],seen)>1.6:
        seen=T['normalbg']
        lcd=bevel_box(24,24,seen,shade_c,light_c,mix(shade_c,seen,.5),mix(light_c,seen,.5)) if clean_chassis else lcd
        if not clean_chassis:lcd.paste(rgb(seen)+(255,),(2,2,22,22))
    for n in('lcd','box','rack'):save(n,lcd)
    # Recessed input/dropdown well: machined 2px Winamp bevel into the housing (dark top/left, bright bottom/right).
    metals=sorted({hexa(c) for _,c in band.crop((8,0,267,17)).convert('RGB').getcolors(1<<16)},key=lum) if not clean_chassis else [mix(dom,'#000000',.12),dom,mix(dom,'#ffffff',.12)]
    dk_base=mix(metals[len(metals)//2],metals[0],.15)
    socket=hexa(down.getpixel((0,1))) if lum(hexa(down.getpixel((0,1))))<.05 else '#080810'
    save('field',bevel_box(24,24,seen,shade_c,light_c,mix(shade_c,seen,.55),mix(light_c,dk_base,.55)))
    # ---- dark recessed machined gunmetal keys for all non-transport controls (only CBUTTONS/SHUFREP transport stays bright silver)
    led_off=S.at('shufrep',34,5);led_on=S.at('shufrep',34,35)
    green_hi=hexa(S.im['text'].getpixel((0,1)))
    if lum(green_hi)>lum(led_on):led_on=green_hi
    def deck_key(w,h,fill,hi,lo,sunk_rim=False,led=None):
        im=flat(socket,w,h);p=im.load()
        top_c,mid_c,bot_c=mix(fill,hi,.15),fill,mix(fill,lo,.20)
        if sunk_rim:top_c,mid_c,bot_c=mix(fill,lo,.22),fill,mix(fill,hi,.08)
        for y in range(2,h-2):
            c=top_c if y==2 else (bot_c if y==h-3 else mid_c)
            for x in range(2,w-2):p[x,y]=rgb(c)+(255,)
        for x in range(1,w-1):p[x,1]=rgb(hi)+(255,);p[x,h-2]=rgb(lo)+(255,)
        for y in range(1,h-1):p[1,y]=rgb(hi)+(255,);p[w-2,y]=rgb(lo)+(255,)
        p[w-2,1]=rgb(mix(hi,lo,.5))+(255,);p[1,h-2]=rgb(mix(hi,lo,.5))+(255,)
        if led:
            # 3x2 recessed Winamp LED at (2..4, 2..3) with 1px recess bezel at x=5 / y=4: stays strictly inside slice=6.
            bulb_hi=mix(led,'#ffffff',.18) if lum(led)>.15 else led
            for x in range(2,5):p[x,2]=rgb(bulb_hi)+(255,);p[x,3]=rgb(led)+(255,);p[x,4]=rgb(mix(hi,fill,.45))+(255,)
            for y in range(2,5):p[5,y]=rgb(mix(hi,fill,.45))+(255,)
        return im
    dk_fill=dk_base;dk_over=mix(dk_fill,light_c,.18);dk_down=mix(dk_fill,'#000000',.28)
    q_fill=mix(dk_fill,T['normalbg'],.35);q_down=mix(dk_fill,T['normalbg'],.52);off_fill=mix(dk_fill,T['normalbg'],.42)
    ch_fill=(T['selectedbg'] if ratio(T['selectedbg'],dk_fill)>=1.5 else seen) if clean_chassis else mix(dk_fill,'#000000',.16)
    ch_hi=mix(light_c,led_on,.32);go_hi=mix(light_c,led_on,.22)
    go_key=deck_key(24,16,ch_fill,go_hi,shade_c)
    save('go',go_key);save('cap',go_key)
    save('goover',deck_key(24,16,dk_over,mix(go_hi,'#ffffff',.22),shade_c))
    save('godown',deck_key(24,16,dk_down,shade_c,go_hi,True))
    save('key',deck_key(24,16,dk_fill,light_c,shade_c))
    save('keyover',deck_key(24,16,dk_over,mix(light_c,'#ffffff',.28),shade_c))
    save('keydown',deck_key(24,16,dk_down,shade_c,light_c,True))
    save('quiet',deck_key(24,16,q_fill,mix(light_c,dk_fill,.32),socket))
    save('quietover',deck_key(24,16,dk_fill,light_c,shade_c))
    save('quietdown',deck_key(24,16,q_down,socket,mix(light_c,dk_fill,.28),True))
    save('off',deck_key(24,16,off_fill,mix(light_c,dk_fill,.55),socket))
    save('toggle',deck_key(24,16,dk_fill,light_c,shade_c,False,led_off))
    save('toggledown',deck_key(24,16,dk_down,shade_c,light_c,True,led_off))
    save('toggleon',deck_key(24,16,ch_fill,ch_hi,shade_c,False,led_on))
    save('toggledownon',deck_key(24,16,dk_down,shade_c,ch_hi,True,led_on))
    save('chosen',deck_key(24,16,ch_fill,ch_hi,shade_c,False,led_on))
    # A cover lies in the same recess, and a menu is a screen with the housing's own edge round it.
    hole=lcd.copy();hole.paste((0,0,0,0),(1,1,23,23));save('cover',hole);save('list',hole)
    rim=nine(stack(main.crop((0,0,275,4)),band,foot),4,4,4,4,32,32);rim.paste(nine(lcd,2,2,2,2,24,24),(4,4));save('menu',rim);save('notice',rim)
    save('page',lcd);save('groove',C('pledit',36,42,8,29));save('thumb',C('pledit',52,53,8,18))
    # The line over the dock: the housing's own inner edge, dark then light.
    line=lambda w,a=0:stack(main.crop((120,13,120+w,14)),main.crop((120,14,120+w,15)))
    save('now',paste(new(24,8),line(24),0,0));strip=new(24,12);strip.paste(line(18),(3,1));save('strip',strip)
    # ---- the readings
    def box(x,w,word,s):
        if clean_chassis:
            b=bevel_box(s,12,seen,shade_c,light_c);ink_c=readable(T['normal'],[seen])
            for i,c in enumerate(word):paste(b,mask(c,ink_c),3+i*5,3)
            g=new(w-s,12);lbl='KBPS' if w==40 else 'KHZ';u_ink=readable(T['normal'] if lum(dom)<.35 else '#181818',[dom])
            for i,c in enumerate(lbl):
                if 2+i*4<g.width-3:paste(g,mask(c,u_ink),2+i*4,3)
            return join(b,g)
        b=C('main',x,40,s,12);g=C('main',x+s,40,w-s,12);ground=max(g.convert('RGB').getcolors(999))[1]
        for i,c in enumerate(word):b.paste(letter(c),(3+i*5,3))
        return join(b,loose(g,34,ground))                  # the unit's letters, off the metal they stand on
    rate,freq=box(108,40,'320',20),box(153,33,'44',15)
    H=[4,9,7,10,8,5,8,6,4]
    def spectrum(H):
        """The analyzer at rest: nineteen colors of viscolor.txt, three pixels to a bar, on the dotted screen of main.bmp's own background color."""
        b=bevel_box(len(H)*3+2,12,seen,shade_c,light_c) if clean_chassis else nine(C('main',108,40,20,12),1,1,1,1,len(H)*3+2,12)
        p=b.load()
        for i,v in enumerate(H):
            v=min(9,v)
            for j in range(v):
                for k in(0,1):p[1+i*3+k,10-j]=rgb(S.vis[2+min(15,round((9-j)*15/9))])+(255,)
            if v<9:
                for k in(0,1):p[1+i*3+k,10-v]=rgb(S.vis[23])+(255,)
        return b
    gap=lambda n:new(n,12);save('readout',join(spectrum(H[1:7]),gap(1),rate,gap(1),freq));save('cardread',join(spectrum(H),gap(2),rate,gap(2),freq))
    # The lit word with its glow, off its metal: how far each point is from the unlit ground to the full color is how solid it is.
    stereo=C('monoster',0,0,29,12);p=stereo.load();full=max(stereo.convert('RGB').getcolors(999),key=lambda n:max(n[1])*3-sum(n[1])+max(n[1]))[1];ground=p[0,0][:3];axis=[a-b for a,b in zip(full,ground)];span=sum(v*v for v in axis) or 1
    for y in range(12):
        for x in range(29):k=sum((c-g)*v for c,g,v in zip(p[x,y],ground,axis))/span;p[x,y]=full+(round(255*max(0,min(1,k))) if k>.05 else 0,)
    save('stereo',stereo)
    bolt=loose(C('main',247,87,21,22),24);bb=bolt.getbbox()
    opaque=sum(1 for y in range(bolt.height) for x in range(bolt.width) if bolt.getpixel((x,y))[3]>0)
    if clean_chassis and (not bb or opaque/(bolt.width*bolt.height)>.62):
        # Illustrated skin has no isolated corner emblem here (just cropped casing): keep it clean.
        bolt_out=new(4,4)
    else:
        bolt_out=bolt.crop(bb) if bb else new(4,4)
    save('badge',bolt_out);save('emblem',bolt_out,'')
    # ---- the list: colors of pledit.txt
    sel,black=T['selectedbg'],T['normalbg'];over=mix(black,sel,.38)
    save('row',stack(flat(black,8,7),flat(mix(black,T['normal'],.09),8,1)));save('rowon',flat(over));save('rownow',flat(sel))
    # Sidebar active entry: classic Winamp blue with a crisp 1px recessed bevel instead of a flat fill.
    save('on',bevel_box(16,16,sel,mix(sel,'#000000',.45),mix(sel,'#ffffff',.28)))
    save('navover',flat(over));save('chip',bevel_box(16,16,sel,mix(sel,'#000000',.35),mix(sel,'#ffffff',.22)))
    tri=lambda c:(lambda im:im.crop(im.getbbox()))(paint(C('playpaus',3,0,6,9),c))
    def paint(im,c):
        g=S.im['playpaus'].getpixel((4,4));p=im.load()
        for y in range(im.height):
            for x in range(im.width):p[x,y]=rgb(c)+(255,) if sum(abs(a-b) for a,b in zip(p[x,y][:3],g))<60 else (0,0,0,0)
        return im
    save('cur',tri(readable(T['current'],[sel])))
    for n,c in(('ok',S.vis[13]),('warn',S.vis[8]),('bad',S.vis[2])):k=flat(mix(black,c,.13),16,16);b=flat(c,16,16);b.paste(k.crop((1,1,15,15)),(1,1));save(n,b)
    pick=flat(T['normal'],16,16);pick.paste((0,0,0,0),(2,2,14,14));save('pick',pick,'');save('hp',new(8,8))
    face=up.getpixel((up.width//2,up.height//2));press=down.getpixel((down.width//2,down.height//2))
    bars=sorted({hexa(c) for _,c in metal(4,14).crop((0,2,4,12)).convert('RGB').getcolors(999)},key=lum)
    mq_bg=hexa(max(C('main',111,24,154,12).convert('RGB').getcolors(4096))[1])
    mq_ink=readable(ink(C('text',0,0,130,6),S.im['text'].getpixel((150,0))),[mq_bg])
    return dict(face=hexa(face),press=hexa(press),dark=dark,darker=darker,metal=[metals[0],metals[len(metals)//2],metals[-1]],bar=[bars[0],bars[-1]],over=over,gold=[S.at('titlebar',80,6),S.at('titlebar',80,5),S.at('titlebar',80,8)],spark=S.at('titlebar',35,4),
        light=light_c,shade=shade_c,screen=seen,word=ink(C('titlebar',145,5,40,6),S.im['titlebar'].getpixel((142,8))),level=[S.at('volume',30,i*15+5) for i in(2,14,20,27)],green=hexa(S.im['text'].getpixel((0,1))),edge=hexa(up.getpixel((2,1))),
        dk_fill=dk_fill,dk_over=dk_over,dk_down=dk_down,q_fill=q_fill,ch_fill=ch_fill,off_fill=off_fill,led_on=led_on,mq_ink=mq_ink,mq_bg=mq_bg,eq_line=eq_line)

# ---------------------------------------------------------------- the windows of the rack
def title_words(gen,tl):
    """NOW PLAYING, COVER and VISUALIZER / LYRICS in the title letters of GEN.BMP, between the playlist title's own gold caps (joined).
    Only for the stock playlist window: other skins paint their titles, and get their own small letters instead."""
    if gen is None or gen.width<194 or gen.height<95:return {}
    edge=gen.getpixel((193,0));y=88;L=[];x=0
    while x<gen.width and len(L)<26:
        if gen.getpixel((x,y+3))==edge:x+=1;continue
        a=x
        while x<gen.width and gen.getpixel((x,y+3))!=edge:x+=1
        L.append(gen.crop((a,y,x,y+7)))
    if len(L)!=26 or max(q.width for q in L)>14:return {}
    out={}
    for k,t in dict(now='NOW PLAYING',cover='COVER',stage='VISUALIZER / LYRICS').items():
        w=sum(L[ord(c)-65].width+1 if c.isalpha() else 5 for c in t);im=Image.new('RGBA',(w+18,20))
        for i in range(im.width):im.paste(tl.crop((5,0,6,20)),(i,0))
        im.paste(tl.crop((0,0,4,20)),(0,0));im.paste(tl.crop((96,0,100,20)),(im.width-4,0));x=9
        for c in t:
            if c==' ':x+=5;continue
            if c=='/':
                # GEN.BMP has letters only: a stroke in their own colors.
                tone=max((q for l in L for q in (l.convert('RGB').get_flattened_data() if hasattr(l,'get_flattened_data') else l.convert('RGB').getdata())),key=sum)
                for j in range(7):im.putpixel((x+(6-j)//2,4+j),tone+(255,))
                x+=5;continue
            q=L[ord(c)-65]
            for i in range(q.width):
                for j in range(7):
                    p=q.getpixel((i,j))
                    if sum(p)>330:im.putpixel((x+i,4+j),p+(255,))
            x+=q.width+1
        out[k]=im
    return out
def window_parts(S,save,C):
    # The rolled-up main window is a strip of its own in titlebar.bmp, with its own little seek bar.
    save('w-shade',C('titlebar',27,29,275,14));save('w-shade-pos',C('titlebar',0,36,17,7));save('w-shade-knob',C('titlebar',20,36,3,7))
    # The balance, at rest in the middle. A skin without balance.bmp shows its volume there, as the program did.
    q=S.im['balance'] or S.im['volume'];bal=q.crop((9,0,47,13)).convert('RGBA')
    if q.height>=433:bal.paste(q.crop((15,422,29,433)),(12,1))
    save('w-balance',bal)
    # The playlist window with two equal sides: the right one is the left one's own pixels, mirrored. No scrollbar gutter.
    left,tl,tr,bl=C('pledit',0,42,12,29),C('pledit',0,0,25,20),C('pledit',153,0,25,20),C('pledit',0,72,125,38);rail=ImageOps.mirror(left)
    save('pl-right-sym',rail)
    # Its top right corner: mirrored too, with the original window keys laid in.
    keys=ImageOps.mirror(tl);q=(0,2,22,13) if S.stock_list else(0,0,25,14);keys.paste(tr.crop(q),q[:2]);save('pl-keys',keys)
    # Above the original bottom bar the stock window keeps the outer 12 columns of its own right side, which meet it.
    save('pl-right-bar',C('pledit',39,42,12,29) if S.stock_list else rail);save('pl-keys-bar',tr if S.stock_list else keys)
    foot=bl.crop((0,30,125,38));save('pl-foot-l',foot);save('pl-foot-r',ImageOps.mirror(foot));save('pl-foot',C('pledit',179,30,25,8))
    # Rolled up: pledit.bmp has a strip for that as well.
    for n,x,y,w in(('l',72,42,25),('m',72,57,25),('r',99,42,50)):save('pl-shade-'+n,C('pledit',x,y,w,14))
    for n,im in(title_words(S.im['gen'],C('pledit',26,0,100,20)) if S.stock_list else {}).items():save('title-'+n,im)
def eq_parts(S,save):
    """The equalizer window: eqmain.bmp as it is, and the rolled-up strip of eq_ex.bmp. Returns the 19 colors of
    its curve, top first, or nothing when neither the skin nor the stock archive has the sheet."""
    own,stock=S.im['eqmain'],S.stock_eq['eqmain'];have=own.height if own else 0
    if own and(own.width<275 or have<116):own,have=None,0
    if stock and(stock.width<275 or stock.height<315):stock=None
    if not stock and have<315:return None
    im=stock.copy() if stock else own
    if own and stock:im.paste(own,(0,0))
    if have<315:S.borrowed.append('eqmain'+(' (part)' if own else ''))
    C=lambda x,y,w,h:im.crop((x,y,x+w,y+h)).convert('RGBA')
    save('eq-bg',C(0,0,275,116));save('eq-title',C(0,134,275,14) if not own or have>=148 else C(0,0,275,14))
    sliders=C(13,164,209,129)
    if own and have<293:
        # The skin stops short of its sliders: the stock ones without their ground, so its own picture shows.
        sliders=new(209,129)
        for i in range(28):
            x,y=i%14*15,i//14*65;sliders.paste(loose(stock.crop((13+x,164+y,27+x,227+y)).convert('RGBA'),40),(x,y))
    save('eq-sliders',sliders)
    for n,x,y,w,h in(('thumb',0,164,11,11),('thumb-down',0,176,11,11),('on',10,119,26,12),('on-down',128,119,26,12),('on-on',69,119,26,12),('on-on-down',187,119,26,12),
        ('auto',36,119,32,12),('auto-down',154,119,32,12),('auto-on',95,119,32,12),('auto-on-down',213,119,32,12),('presets',224,164,44,12),('presets-down',224,176,44,12),
        ('graph-bg',0,294,113,19),('graph-col',115,294,1,19),('preamp-line',0,314,113,1),('close-down',0,125,9,9)):save('eq-'+n,C(x,y,w,h))
    # A skin older than eq_ex.bmp rolls up to its own title bar, not to the stock one's blue.
    for ex in(S.im['eq_ex'],None if own else S.stock_eq['eq_ex']):
        if ex and ex.width>=275 and ex.height>=14:save('eq-shade',ex.crop((0,0,275,14)).convert('RGBA'));break
    else:save('eq-shade',C(0,134,275,14) if not own or have>=148 else C(0,0,275,14))
    return ['#%02x%02x%02x'%im.getpixel((115,294+i)) for i in range(19)]
def preview(S,to):
    """The main window as it looks when it opens, 275 by 116."""
    im=S.cut('main',0,0,275,116);C=S.cut;put=lambda b,x,y:im.alpha_composite(b,(x,y))
    put(C('titlebar',27,0,275,14),0,0)
    if 'monoster' not in S.borrowed:put(C('monoster',29,12,27,12),212,41);put(C('monoster',0,0,29,12),239,41)
    put(C('volume',0,18*15,68,13),107,57)
    if S.raw_size.get('volume',(68,433))[1]>=433:put(C('volume',15,422,14,11),107+33,58)
    put(C('posbar',0,0,248,min(10,S.raw_size.get('posbar',(0,10))[1])),16,72)
    for x,w in((0,23),(23,23),(46,23),(69,23),(92,22)):put(C('cbuttons',x,0,w,18),16+x,88)
    put(C('cbuttons',114,0,22,16),136,89);put(C('shufrep',28,0,47,15),164,89);put(C('shufrep',0,0,28,15),210,89);put(C('shufrep',0,61,46,12),219,58)
    im.convert('RGB').save(to)

# ---------------------------------------------------------------- the small letters as a font
def outline(cells):
    """The edge of a set of pixels as closed loops, holes the other way round."""
    edge={}
    for x,y in cells:
        for a,b,near in(((x,y),(x+1,y),(x,y-1)),((x+1,y),(x+1,y+1),(x+1,y)),((x+1,y+1),(x,y+1),(x,y+1)),((x,y+1),(x,y),(x-1,y))):
            if near not in cells:edge.setdefault(a,[]).append(b)
    loops=[]
    while edge:
        start=min(edge);at,way,loop=start,None,[]
        while True:
            ways=edge[at]
            # Where two pixels touch by a corner, keep to the one we are on.
            to=ways[0] if len(ways)<2 or not way else next((w for w in ways if (w[0]-at[0],w[1]-at[1])==(-way[1],way[0])),ways[0])
            ways.remove(to)
            if not ways:del edge[at]
            step=(to[0]-at[0],to[1]-at[1])
            if step!=way:loop.append(at)
            at,way=to,step
            if at==start:break
        if len(loop)>1 and (loop[1][0]-loop[0][0]==0)==(way[0]==0):loop=loop[1:]
        loops.append(loop)
    return loops
def write_font(glyphs,cmap,widths,family,path):
    """A small TrueType file: 1000 units to the em, 125 to a pixel, so 8 px text shows each pixel as one."""
    p16=lambda *v:struct.pack('>%dh'%len(v),*v);u16=lambda *v:struct.pack('>%dH'%len(v),*v);u32=lambda *v:struct.pack('>%dI'%len(v),*v)
    glyf,loca,hmtx,most,loopsmost=b'',[0],b'',0,0;box=[0,0,0,0]
    for cells,width in zip(glyphs,widths):
        loops=[[(x*125,750-y*125) for x,y in l] for l in outline(set(cells))];pts=[q for l in loops for q in l];g=b'';lsb=0
        if pts:
            xs,ys=[q[0] for q in pts],[q[1] for q in pts];lsb=min(xs);box=[min(box[0],lsb),min(box[1],min(ys)),max(box[2],max(xs)),max(box[3],max(ys))];n=-1;ends=[]
            for l in loops:n+=len(l);ends.append(n)
            g=p16(len(loops),min(xs),min(ys),max(xs),max(ys))+u16(*ends)+u16(0)+bytes([1]*len(pts))
            g+=b''.join(p16(b-a) for a,b in zip([0]+xs,xs))+b''.join(p16(b-a) for a,b in zip([0]+ys,ys));most=max(most,len(pts));loopsmost=max(loopsmost,len(loops))
        glyf+=g+b'\0'*(-len(g)%4);loca.append(len(glyf));hmtx+=struct.pack('>Hh',width,lsb)
    chars=sorted(cmap)+[0xFFFF];n=len(chars);k=1
    while k*2<=n:k*=2
    sub=u16(4,16+8*n,0,n*2,k*2,k.bit_length()-1,n*2-k*2)+u16(*chars)+u16(0)+u16(*chars)+u16(*[(cmap.get(c,0)-c)&0xFFFF if c!=0xFFFF else 1 for c in chars])+u16(*[0]*n)
    names=[(1,family),(2,'Regular'),(3,family),(4,family),(6,re.sub(r'[^A-Za-z0-9-]','',family))];rec=text=b''
    for i,t in names:t=t.encode('utf-16-be');rec+=u16(3,1,0x409,i,len(t),len(text));text+=t
    T={'OS/2':u16(4)+p16(600)+u16(400,5,0)+p16(650,600,0,75,650,600,0,350,50,300,0)+b'\0'*10+u32(1,0,0,0)+b'NONE'+u16(64,min(cmap),min(max(cmap),0xFFFF))+p16(875,-125,0)+u16(875,125)+u32(1,0)+p16(625,750)+u16(0,32,1),
       'cmap':u16(0,1,3,1)+u32(12)+sub,'glyf':glyf,'head':u32(0x10000,0x10000,0,0x5F0F3CF5)+u16(3,1000)+b'\0'*16+p16(*box)+u16(0,8)+p16(2,1,0),
       'hhea':u32(0x10000)+p16(875,-125,0)+u16(max(widths))+p16(0,0,box[2],1,0,0,0,0,0,0,0)+u16(len(glyphs)),'hmtx':hmtx,'loca':u32(*loca),
       'maxp':u32(0x10000)+u16(len(glyphs),most,loopsmost,0,0,2,0,0,0,0,0,0,0,0),'name':u16(0,len(names),6+12*len(names))+rec+text,'post':u32(0x30000,0)+p16(-100,50)+u32(1,0,0,0,0)}
    total=lambda d:sum(struct.unpack('>%dI'%((len(d)+3)//4),d+b'\0'*(-len(d)%4)))&0xFFFFFFFF
    n=len(T);k=1
    while k*2<=n:k*=2
    head=u32(0x10000)+u16(n,k*16,k.bit_length()-1,(n-k)*16);at=12+16*n;data=b'';where={}
    for t,d in sorted(T.items()):where[t]=at+len(data);head+=t.encode()+u32(total(d),at+len(data),len(d));data+=d+b'\0'*(-len(d)%4)
    whole=bytearray(head+data);struct.pack_into('>I',whole,where['head']+8,(0xB1B0AFBA-total(bytes(whole)))&0xFFFFFFFF)
    open(path,'wb').write(whole)
def key_font(S,path,family):
    """The letters of TEXT.BMP, pixel for pixel, so the words on keys match SHUFFLE and the song's own line."""
    def reader(im):
        b=im.getpixel((150,0))[:3]
        return lambda col,row:{(x,y) for y in range(6) for x in range(5) if sum(abs(p-q) for p,q in zip(im.getpixel((col*5+x,row*6+y))[:3],b))>90}
    cells=reader(S.cut('text',0,0,155,18));dens=sum(len(cells(i,0)) for i in range(26))/(26*30)
    # Blobby, inverted or damaged letters: the stock ones instead.
    if not .18<=dens<=.55:cells=reader(decode(unzip(STOCK)['text']).convert('RGBA'))
    src={ch:cells(i,0) for i,ch in enumerate('ABCDEFGHIJKLMNOPQRSTUVWXYZ"@')}
    for col,ch in((0,'0'),(1,'1'),(2,'2'),(3,'3'),(4,'4'),(5,'5'),(6,'6'),(7,'7'),(8,'8'),(9,'9'),(10,'\u2026'),(12,':'),(13,'('),(14,')'),(15,'-'),(16,"'"),(17,'!'),(18,'_'),(19,'+'),(20,'\\'),(21,'/'),(22,'['),(23,']'),(24,'^'),(25,'&'),(26,'%'),(28,'='),(29,'$'),(30,'#')):src[ch]=cells(col,1)
    for col,ch in((0,'\u00c2'),(1,'\u00d6'),(2,'\u00c4'),(3,'?'),(4,'*')):src[ch]=cells(col,2)
    # Signs the sheet lacks, on the same grid.
    src.update({'.':{(1,5)},',':{(2,4),(2,5),(1,5)},'\u00b7':{(2,2),(2,3)},'\u2192':{(0,2),(1,2),(2,2),(3,2),(4,2),(2,0),(3,1),(3,3),(2,4)}});src[';']=src[':']|{(1,5)}
    glyphs,widths,cmap=[{(0,0),(3,0),(0,5),(3,5)},set()],[625,500],{0x20:1}
    for ch,c in src.items():cmap[ord(ch)]=len(glyphs);glyphs.append(c);widths.append(750 if any(x==4 for x,_ in c) else 500 if ch in "!.,:;'\u00b7" else 625)
    for ch in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ':cmap[ord(ch.lower())]=cmap[ord(ch)]
    for lo,hi in(('\u00e2','\u00c2'),('\u00f6','\u00d6'),('\u00e4','\u00c4'),('\u00c9','E'),('\u00e9','E'),('\u2013','-'),('\u2014','-'),('\u2018',"'"),('\u2019',"'")):cmap[ord(lo)]=cmap[ord(hi)]
    write_font(glyphs,cmap,widths,family,path)

def wsz_box(S):
    b=S.cut('pledit',126,72,150,38).crop((10,11,94,17)).convert('RGB').getcolors(999);return hexa(max(b)[1])
art=lambda t,dx,dy:frozenset((x+dx,y+dy) for y,l in enumerate(t.split()) for x,c in enumerate(l) if c=='#')
HEART=art('..###...###.. .#####.#####. ############# ############# ############# .###########. ..#########.. ...#######... ....#####.... .....###..... ......#......',1,3)
HEARTI=art('..#.....#.. .###...###. #####.##### ########### .#########. ..#######.. ...#####... ....###.... .....#.....',2,4)
# ---------------------------------------------------------------- the skin
def pl_times_w(im):
    """Inner width of PLEDIT.BMP's bottom-right selected/total time box (starts at x=8, default 88)."""
    rgb_im=im.convert('RGB');bg=rgb_im.getpixel((20,13))
    diff=lambda a,b:sum(abs(p-q) for p,q in zip(a,b))
    if any(diff(rgb_im.getpixel((x,y)),bg)>35 for x in range(10,45) for y in range(12,16)):return 88
    for x in range(48,93):
        if all(diff(rgb_im.getpixel((x,y)),bg)>50 for y in range(11,17)):return max(44,x-10)
    return 88
def build(path,N,slug,name,fonts,digest='',file=''):
    """Fills the empty folder N. Returns what was borrowed, what color was moved to be readable, and the lowest contrast."""
    S=Sheets(path);X=cut(S,N+'/art');T=S.txt;moved=[];preview(S,N+'/preview.png')
    Q=X['gold']
    def fit(what,ink,*on):
        r=readable(ink,list(on))
        if r!=ink:moved.append(f'{what} {ink} to {r}')
        return r
    black,sel=T['normalbg'],T['selectedbg'];over,metal,bar=X['over'],X['metal'],X['bar'];list_=[black,over];dim=mix(black,T['normal'],.68)
    alert=[mix(black,S.vis[i],.13) for i in(13,8,2)]
    ink=fit('list text',T['normal'],*list_,*alert,X['screen']);dims=fit('second line',dim,*list_,*alert,X['screen']);now=fit('current song',T['current'],sel);white=fit('words on panel',T['current'],black,X['screen'])
    grey=fit('small words on panel',dim,black,X['screen'])
    go_ink=fit('words on a play key',X['led_on'],X['ch_fill'],X['dk_over']);go_down=fit('words on a pressed play key',mix(X['led_on'],X['dk_down'],.15),X['dk_down'])
    key=fit('words on a dark key',mix(X['word'],X['face'],.22),X['dk_fill'],X['dk_over']);press=fit('words on a pressed dark key',mix(X['word'],X['dk_fill'],.12),X['dk_down'])
    chosen=fit('words on a lit key',X['led_on'],X['ch_fill']);quiet=fit('words on a quiet key',mix(X['word'],X['dk_fill'],.24),X['q_fill'],X['dk_fill']);off=fit('words on a disabled key',mix(X['word'],X['dk_fill'],.45),X['off_fill'])
    acc=fit('chosen words',T['current'],*list_);bad=fit('errors',mix(S.vis[2],'#ffffff',.35),*list_,alert[2]);metalbad=fit('errors on panel',mix(S.vis[2],'#ffffff',.35),black,X['screen'])
    # Heading ink: the title trim where it reads well on the list, else the ink of the current song.
    gold=Q[1] if ratio(Q[1],black)>=7 else acc
    # Readings on the playlist's bottom bar stand on that sheet's own screen.
    box=wsz_box(S);boxink=next((c for c in(T['normal'],X['mq_ink']) if ratio(c,box)>=4.5),readable(T['normal'],[box]))
    # Grey words on a key nearly as dark as the list look switched off; such keys carry the list's own ink.
    tab=key if ratio(key,X['dk_fill'])>=5.5 or ratio(X['dk_fill'],black)>=1.35 else fit('words on a window key',T['normal'],X['dk_fill'],X['dk_over'])
    CLEAR='#00ffffff'
    P=dict(ink=ink,dim=dims,accent=acc,logo=fit('mark',Q[1],*bar),compactLogo=ink,shadow='',line=X['light'],mat=black,list=black,listInk=ink,listDim=dims,listAccent=acc,nowInk=now,nowDim=fit('second line of the current song',mix(T['current'],sel,.16),sel),
     rule=mix(black,T['normal'],.09),hover=over,case=black,panel=black,panelLine=X['light'],sepDark=X['shade'],sepLight=mix(black,X['light'],.45),titleInk=white,titleDim=grey,
     keyInk=key,keyDownInk=press,chosenInk=chosen,quietInk=quiet,offInk=off,goInk=go_ink,goDownInk=go_down,capInk=go_ink,keyShadow='',goShadow='',capShadow='',keyBold=False,goBold=True,keyHover=CLEAR,navHover=CLEAR,go='a-go',selInk=now,focus=Q[1],bad=bad,titleBad=metalbad,floatShadow='#99000000',
     plateInk=fit('plate words',X['word'],*bar),plateShadow='',sectionInk=fit('section words',X['word'],*bar),barInk=fit('bar words',X['word'],*bar),barShadow='',chipInk=now,track=black,trackLine=X['light'],trackShade=X['shade'],fill=[],level=X['level'],knob='a-knob',levelKnob='a-orb',cel='',mqInk=X['mq_ink'],mqBg=X['mq_bg'],
     **(dict(eqLine=X['eq_line']) if X['eq_line'] else {}),gold=gold,vis=[S.vis[i] for i in range(24)],boxInk=boxink,tabInk=tab,sel=sel,
         fx=dict(cover=black,aura=sel,drop='#000000',ink=ink,lamp=X['green'],peak=S.vis[23],level=[S.vis[i] for i in(15,10,6,2)],gold=[Q[0],Q[1],mix(Q[1],'#000000',.68)],edge=[X['shade'],X['light']],bare=True))
    # Hearts are icons, not sheet art: they stand on the icon font's own grid.
    def heart(n,cells,tone):
        im=Image.new('RGBA',(15,13))
        for x,y in cells:im.putpixel((x,y-2),rgb(tone(y) if callable(tone) else tone)+(255,))
        im.save(f'{N}/art/{n}.png')
    # Gold, like the trims; where that cannot be seen on the list, the color of the chosen song.
    plain=min(ratio(c,g) for c in(Q[1],X['spark']) for g in(black,sel))<1.6;hue=readable(T['current'],[black,sel],3)
    heart('heart',HEART,(lambda y:hue) if plain else lambda y:Q[0] if y<4 else Q[1] if y<7 else X['spark'] if y<11 else mix(X['spark'],'#000000',.25));heart('a-hearto',HEART-HEARTI,dims);heart('a-heartn',HEART-HEARTI,P['nowDim'])
    reg_font,bold_font,font_family,font_dir=fonts
    shutil.copy2(reg_font,N+'/regular.ttf')
    shutil.copy2(bold_font,N+'/bold.ttf')
    if font_dir and os.path.exists(font_dir+'/OFL.txt'):shutil.copy2(font_dir+'/OFL.txt',N+'/OFL.txt')
    key_family=f'Winamp Key {slug}'
    try:key_font(S,N+'/key.ttf',key_family)
    except Exception as e:
        print('key font:',e)
        if font_dir and os.path.exists(font_dir+'/key.ttf'):shutil.copy2(font_dir+'/key.ttf',N+'/key.ttf')
    F=lambda art,*s,**k:dict(art=art,slice=list(s) if len(s)==4 else [s[0]]*4,**k);wide=lambda n:Image.open(f'{N}/art/a-{n}.png').width
    keysize={n:[wide('t-'+n),h,on] for n,h,on in(('shuffle',15,1),('prev',18,0),('play',18,0),('pause',18,0),('next',18,0),('repeat',15,1),('repeat1',15,1),('lyrics',15,0))}
    FR=dict(tray=F('tray',16,110,7,150,tile=True,head=16,crest=dict(art='title',y=0),titleKeys=dict(side=11,top=3,step=10,size=9)),library=F('box',2),rack=F('rack',2),plate=F('plate',2,1,9,1,out=7,bleed=6),section=F('section',2,trimAt=[106,5]),lcd=F('lcd',2,trim=7,cover=50),page=F('page',2),
     list=F('list',2,fill='list',inset=1,barMore=10,edge=1,room=2,barTrim=[210,8],trimHigh=7),row=F('row',1),rowNow=F('rownow',1),rowOn=F('rowon',1),readout=F('readout',0,high=20,wide=wide('readout'),badge=['badge',wide('badge')],more=['stereo',29]),
     player=F('card',16,60,7,60,tile=True,bottom=5,head=14,room=76,cover=64,screen=4,crest=dict(art='cardtitle',y=0),titleKeys=dict(side=11,top=3,step=10,size=9),strip=dict(art='cardread',more='stereo',at=wide('cardread')+4,badge='badge',high=20,lead=5)),
     now=F('now',3,1,1,1,bottom=8,bleed=2),menu=F('menu',6),notice=F('notice',6),ok=F('ok',2),warn=F('warn',2),bad=F('bad',2),keycap=F('key',4),chip=F('chip',2))
    EV=dict(playPause='spectrum-burst',like='bolt-glint',volume='peak-hold-lamps',theme='none',remove='none',undo='none',sort='none',loading='none',sleep='none')
    json.dump(dict(schema=1,id=slug,name=name,version=VERSION,source=dict(file=(file or os.path.basename(path))[:200],sha256=digest),wszDeck=True,eq=bool(X['eq_line']),plTimesW=pl_times_w(S.cut('pledit',126,72,150,38)),cursors=pointers(S.files,N+'/art'),titles=os.path.isfile(N+'/art/a-title-now.png'),stageTitle=os.path.isfile(N+'/art/a-title-stage.png'),font=font_family,fonts=['regular.ttf','bold.ttf'],keyFont=key_family,keyFontFile='key.ttf',keyFontUnits=8,fontSize=12,defaultMode='a',nightMode='a',themes={'*':'a'},
     smooth=True,pixel=1.5,radius=0,corner=0,gauge='sprite',seekHigh=10,levelHigh=6,keyHigh=23,goHigh=24,coverCard=False,signs=dict(chevron=chr(0xF0140)),keys=keysize,bank=dict(size=27,cap=27,play=27,toggle=27,gap=0,part=5,pad=0,drop=1,lead=3,room=[262,228]),grip=14,seekGrip=29,typeScale=dict(caption=11,brand=11,bodySmall=11,body=12,subtitle=13,title=15,displayLarge=14,icon=16),
     slices=dict(key=4,go=4,cap=4,on=2,navOver=1,field=3,bar=2,strip=4,pick=3,cover=2,toggle=6,chosen=6,quiet=4,off=4),palettes=dict(a=P),frames=FR,moveset=dict(profile='winamp',feel='mechanical',events=EV,sound='off',calmSwitch=True)),open(N+'/skin.json','w'),indent=1,ensure_ascii=False)
    low=min((ratio(P[k],g),k) for k,gs in dict(ink=list_+alert+[X['screen']],dim=list_+alert+[X['screen']],accent=list_,gold=[black],tabInk=[X['dk_fill'],X['dk_over']],boxInk=[box],chosenInk=[X['ch_fill']],nowInk=[sel],nowDim=[sel],titleInk=[black],titleDim=[black],keyInk=[X['dk_fill'],X['dk_over']],keyDownInk=[X['dk_down']],quietInk=[X['q_fill']],offInk=[X['off_fill']],goInk=[X['ch_fill'],X['dk_over']],goDownInk=[X['dk_down']],barInk=bar,logo=bar,bad=list_,titleBad=[black]).items() for g in gs)
    return dict(borrowed=S.borrowed,moved=moved,contrast=low)
def ours(folder):
    """The skin.json of a folder this script made, else None."""
    try:d=json.load(open(folder+'/skin.json'));return d if d.get('wszDeck') is True or d.get('moveset',{}).get('profile')=='winamp' else None
    except Exception:return None
def refresh(root):
    """Cuts every skin made from an archive we kept again, when an older version of this script made it."""
    import subprocess
    done,failed=[],[]
    for folder in sorted(glob.glob(os.path.abspath(root)+'/*')):
        was=ours(folder) if not os.path.islink(folder) else None;file=folder+'/source.wsz'
        if not was or not was.get('wszDeck') or was.get('version')==VERSION or not os.path.isfile(file):continue
        r=subprocess.run([sys.executable,'-I',os.path.abspath(__file__),file,'--root',root,'--id',os.path.basename(folder),'--name',str(was.get('name') or os.path.basename(folder)),'--file',str(was.get('source',{}).get('file') or '')],capture_output=True,text=True)
        (failed if r.returncode else done).append(os.path.basename(folder))
    return dict(ok=not failed,refreshed=done,failed=failed,message=f'{len(done)} skins brought up to date'+(f', {len(failed)} could not be' if failed else ''))
def main():
    a=argparse.ArgumentParser();a.add_argument('wsz',nargs='?');a.add_argument('--refresh',action='store_true',help='bring every skin with a kept archive up to date');a.add_argument('--file',help='the name the archive had');a.add_argument('--root',default=SKINS);a.add_argument('--out');a.add_argument('--id');a.add_argument('--name');a.add_argument('--home',help='an installed skin to take the text fonts from');a=a.parse_args()
    if a.refresh:return refresh(a.root)
    if not a.wsz:raise Refused('No file was given.')
    t0=time.monotonic();path=os.path.abspath(a.wsz);base=os.path.basename(path)
    # Checked before anything is written.
    unzip(path);digest=hashlib.sha256(open(path,'rb').read()).hexdigest()
    root=os.path.dirname(os.path.abspath(a.out)) if a.out else os.path.abspath(a.root);stem=re.sub(r'\.(wsz|zip)$','',base,flags=re.I)
    fonts=find_fonts(a.home,root)
    if not fonts:raise Refused('No system sans-serif font (Liberation Sans or DejaVu Sans) was found to build the skin.')
    name=' '.join(re.sub(r'[_]+',' ',re.sub(r'^wsz-','',a.name or stem)).split())[:48] or 'Winamp skin'
    if not a.name and name==name.lower():name=re.sub(r'(^|[ -])(\w)',lambda m:m[1].replace('-',' ')+m[2].upper(),name)
    if a.id or a.out:slug=re.sub(r'[^a-z0-9]+','-',(a.id or os.path.basename(a.out)).lower()).strip('-') or 'wsz'
    elif STOCK and digest==hashlib.sha256(open(STOCK,'rb').read()).hexdigest():slug,name='omamp-classic','omAmp Classic'
    else:
        slug='wsz-'+(re.sub(r'[^a-z0-9]+','-',re.sub(r'^wsz-','',stem.lower())).strip('-')[:48].strip('-') or digest[:8]);first=slug;n=1
        # The same file again is the same skin. Another file under a name already taken gets a number.
        while os.path.lexists(f'{root}/{slug}'):
            was=ours(f'{root}/{slug}')
            if was and was.get('source',{}).get('sha256')==digest:name=was.get('name') or name;break
            n+=1;slug=f'{first}-{n}'
    O=os.path.abspath(a.out) if a.out else f'{root}/{slug}';was=ours(O)
    if was and not a.out and was.get('version')==VERSION and was.get('source',{}).get('sha256')==digest and os.path.isfile(O+'/preview.png') and os.path.isfile(O+'/source.wsz'):
        return dict(ok=True,slug=slug,name=was.get('name') or name,message=f'{was.get("name") or name} is already here')
    if os.path.lexists(O) and not was:raise Refused(f'{O} holds something else.')
    os.makedirs(root,exist_ok=True)
    for old in glob.glob(root+'/.import-*'):
        if time.time()-os.path.getmtime(old)>600:shutil.rmtree(old,True)
    N=tempfile.mkdtemp(prefix='.import-',dir=root);os.chmod(N,0o755)
    try:
        told=build(path,N+'/new',slug,name,fonts,digest,a.file or '')
        if slug=='omamp-classic':shutil.copy2(path,N+'/new/base.wsz')
        # The archive itself, so a later version of this script can cut the skin again (--refresh).
        shutil.copyfile(path,N+'/new/source.wsz')
        if os.path.exists(O):os.rename(O,N+'/old')
        os.rename(N+'/new',O)
    finally:shutil.rmtree(N,True)
    if told['borrowed']:print('from the stock archive or put together:',', '.join(told['borrowed']))
    if told['moved']:print('moved to be readable:','; '.join(told['moved']))
    print('lowest contrast %.2f (%s)'%told['contrast'],'in %.2f s'%(time.monotonic()-t0))
    return dict(ok=True,slug=slug,name=name,message=f'{name} is on')
if __name__=='__main__':
    for s in(signal.SIGTERM,signal.SIGHUP):signal.signal(s,lambda *_:sys.exit(1))
    try:said=main()
    except Refused as e:said=dict(ok=False,message=str(e))
    except OSError as e:said=dict(ok=False,message=f'The skin could not be saved: {e.strerror or e}.')
    except Exception as e:
        import traceback;traceback.print_exc();said=dict(ok=False,message='This skin is built in a way the player cannot read.')
    print(json.dumps(said,ensure_ascii=False));sys.exit(0 if said['ok'] else 1)
