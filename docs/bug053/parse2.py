import re
def bytes_of(h):
    m=re.match(r'(.*?)(?: \+(\d+)(?:×00)?)?$',h.strip()); b=[int(x,16) for x in m.group(1).split()]
    return b+[0]*int(m.group(2) or 0)
sessions=[];cur=None
for line in open('VoyagerCalc-usb.log',encoding='utf-8'):
    t=line[:23]; s=line[25:].rstrip('\n')
    if s.startswith('===='):
        if any(k in s for k in ('done','failed','watchdog')):
            if cur: sessions.append(cur); cur=None
        else: cur={'t':t,'what':s,'ev':[]}
        continue
    if cur is None: continue
    m=re.match(r'SetReport\(Output, id 0, 64\) -> (\S+).*?: (.*)',s)
    if m: cur['ev'].append(('out',m.group(1),bytes_of(m.group(2)))); continue
    m=re.match(r'input callback .*?len 64: (.*)',s)
    if m: cur['ev'].append(('in',None,bytes_of(m.group(1))))
for si,ss in enumerate(sessions):
    if ss['t'][11:16] < '18:34': continue
    dumps=[];writes=[];d=None
    for kind,code,r in ss['ev']:
        if kind=='out' and r[0]==0xFE: d=bytearray(); dumps.append(d)
        elif kind=='out': writes.append((r[2],bytes(r[3:3+r[0]-2]),code))
        elif d is not None and len(d)<2048 and 0<r[0]<64: d+=bytes(r[1:1+r[0]])
    print(si,ss['t'],ss['what'][:40],'dumps',[len(x) for x in dumps],'blocks',[w[0] for w in writes])
    for k,x in enumerate(dumps):
        if len(x)==2048: open(f's{si}_{ss["t"][11:19].replace(":","")}_dump{k}.bin','wb').write(x)
    if writes:
        import pickle; pickle.dump(writes,open(f's{si}_writes.pkl','wb'))
