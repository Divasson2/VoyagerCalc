import re,sys
def bytes_of(h):
    m=re.match(r'(.*?)(?: \+(\d+)×00)?$',h.strip())
    b=[int(x,16) for x in m.group(1).split()]
    return b+[0]*int(m.group(2) or 0)
ops=[];cur=None
for line in open('VoyagerCalc-usb.log',encoding='utf-8'):
    t=line[:23]; s=line[25:].rstrip('\n')
    if s.startswith('===='):
        if 'done' in s or 'failed' in s or 'watchdog' in s:
            if cur: cur['end']=s; ops.append(cur); cur=None
        else: cur={'t':t,'what':s,'in':[],'out':[]}
    elif cur is not None:
        m=re.match(r'input callback .*?len 64: (.*)',s)
        if m: cur['in'].append(bytes_of(m.group(1)))
        m=re.match(r'SetReport\(Output, id 0, 64\) -> (\S+).*?: (.*)',s)
        if m: cur['out'].append((m.group(1),bytes_of(m.group(2))))
for i,o in enumerate(ops):
    data=bytearray()
    for r in o['in']:
        n=r[0]
        if n>=64 or len(data)+n>2048: break
        data+=bytes(r[1:1+n])
    print(i,o['t'],o['what'][:45],'reports in',len(o['in']),'bytes',len(data),'out',len(o['out']),o['end'][:40])
    if len(data)==2048: open(f'read{i}_{o["t"][11:19].replace(":","")}.bin','wb').write(data)
    if o['out'] and o['out'][0][1][1]==0x43:
        w=bytearray()
        for code,r in o['out']: w+=bytes(r[3:3+r[0]-2])
        open(f'write{i}_partial.bin','wb').write(w); print('   write blocks sent',[ (r[2],c) for c,r in o['out']])
