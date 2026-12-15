import sys,subprocess,os,glob
# writes hex/<name>.imem.hex and hex/<name>.dmem.hex (one 32-bit word per line)
def words(b):
    b=b+b'\0'*(-len(b)%4); return [int.from_bytes(b[i:i+4],'little') for i in range(0,len(b),4)]
for elf in sorted(glob.glob('build/*.elf')):
    n=os.path.basename(elf)[:-4]
    subprocess.run(['llvm-objcopy','-O','binary','-j','.text.init','-j','.text',elf,'/tmp/i.bin'],check=True)
    subprocess.run(['llvm-objcopy','-O','binary','-j','.data',elf,'/tmp/d.bin'],check=True)
    iw=words(open('/tmp/i.bin','rb').read()); dw=words(open('/tmp/d.bin','rb').read())
    open(f'hex/{n}.imem.hex','w').write(''.join(f'{w:08X}\n' for w in iw))
    open(f'hex/{n}.dmem.hex','w').write(''.join(f'{w:08X}\n' for w in dw) if dw else '00000000\n')
    print(f'{n:8} imem {len(iw):4} words  dmem {len(dw):3} words' + ('  TOO BIG' if len(iw)>1024 or len(dw)>256 else ''))
