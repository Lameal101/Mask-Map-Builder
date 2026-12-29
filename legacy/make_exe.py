import base64, struct, subprocess, pathlib, gzip
original=pathlib.Path('ui.ps1').read_text()
packed=base64.b64encode(gzip.compress(original.encode('utf-8'),mtime=0)).decode('ascii')
script="$b=[Convert]::FromBase64String('"+packed+"');$m=[IO.MemoryStream]::new($b);$g=[IO.Compression.GZipStream]::new($m,[IO.Compression.CompressionMode]::Decompress);$r=[IO.StreamReader]::new($g);try{$s=$r.ReadToEnd()}finally{$r.Dispose()}; & ([ScriptBlock]::Create($s))"
assert gzip.decompress(base64.b64decode(packed)).decode('utf-8')==original
cmd=r'\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -STA -WindowStyle Hidden -EncodedCommand '+base64.b64encode(script.encode('utf-16le')).decode()
assert len(cmd)<30000
# Single-section x64 PE, Windows GUI subsystem. All imported addresses are resolved by the OS.
asm=r'''
.intel_syntax noprefix
.section .text
.global _start
_start:
  sub rsp,0xe8
  lea rcx,[rip+buffer+1]
  mov edx,32760
  call QWORD PTR [rip+iat]
  test eax,eax
  jz fail
  lea rcx,[rip+buffer]
  lea rdx,[rip+suffix]
  call QWORD PTR [rip+iat+8]
  lea rdi,[rsp+0x20]
  xor eax,eax
  mov ecx,25
  rep stosq
  mov DWORD PTR [rsp+0x60],104
  mov DWORD PTR [rsp+0x28],0x08000000
  lea rax,[rsp+0x60]
  mov QWORD PTR [rsp+0x40],rax
  lea rax,[rsp+0xd0]
  mov QWORD PTR [rsp+0x48],rax
  xor ecx,ecx
  lea rdx,[rip+buffer]
  xor r8d,r8d
  xor r9d,r9d
  call QWORD PTR [rip+iat+16]
  test eax,eax
  jz fail
  xor ecx,ecx
  call QWORD PTR [rip+iat+24]
fail:
  mov ecx,1
  call QWORD PTR [rip+iat+24]
  int3
.org 0x100
imports:
 .long 0x1140,0,0,0x11b0,0x1180
 .zero 20
.org 0x140
 .quad 0x11c0,0x11e0,0x1200,0x1220,0
.org 0x180
iat:
 .quad 0x11c0,0x11e0,0x1200,0x1220,0
.org 0x1b0
 .asciz "KERNEL32.dll"
.org 0x1c0
 .short 0
 .asciz "GetSystemDirectoryA"
.org 0x1e0
 .short 0
 .asciz "lstrcatA"
.org 0x200
 .short 0
 .asciz "CreateProcessA"
.org 0x220
 .short 0
 .asciz "ExitProcess"
.org 0x240
suffix:
 .incbin "command.bin"
buffer:
 .byte 34
 .zero 32768
'''
pathlib.Path('command.bin').write_bytes(cmd.encode('ascii')+b'\0')
pathlib.Path('launch.s').write_text(asm)
subprocess.run(['as','--64','launch.s','-o','launch.o'],check=True)
subprocess.run(['objcopy','-O','binary','-j','.text','launch.o','launch.bin'],check=True)
section=pathlib.Path('launch.bin').read_bytes()
align=lambda v,a:(v+a-1)//a*a
rawsize=align(len(section),512); imagesize=align(0x1000+len(section),4096)
dos=bytearray(128);dos[:2]=b'MZ';struct.pack_into('<I',dos,0x3c,128)
coff=struct.pack('<HHIIIHH',0x8664,1,0,0,0,240,0x22|1)
opt=bytearray(240)
struct.pack_into('<HBBIIIIIQII',opt,0,0x20b,1,0,rawsize,0,0,0x1000,0x1000,0x140000000,4096,512)
struct.pack_into('<HHHHHHIIIIHHQQQQII',opt,40,6,0,0,0,6,0,0,imagesize,512,0,2,0x100,0x100000,0x1000,0x100000,0x1000,0,16)
# Import Directory and IAT data directories.
struct.pack_into('<II',opt,112+8,0x1100,40)
struct.pack_into('<II',opt,112+12*8,0x1180,40)
sh=struct.pack('<8sIIIIIIHHI',b'.text',len(section),0x1000,rawsize,512,0,0,0,0,0xe0000060)
header=bytes(dos)+b'PE\0\0'+coff+opt+sh
exe=header.ljust(512,b'\0')+section.ljust(rawsize,b'\0')
out=pathlib.Path('dist/HDRP_Mask_Map_Builder.exe')
out.parent.mkdir(parents=True,exist_ok=True)
out.write_bytes(exe)
print(out)
