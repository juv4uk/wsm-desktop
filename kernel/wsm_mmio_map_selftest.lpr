{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6 самотест wsm_mmio_map: в╕кно в╕дображення MMIO буду╓ться на масивах, без жодно╖
  прив╕лейовано╖ ╕нструкц╕╖. Перев╕ря╓ б╕ти запис╕в, виб╕р в╕льного слота PML4, в╕дмову
  для ОЗП, ╕демпотентн╕сть, меж╕ й переповнення. Справжн╓ в╕дображення в живих таблицях
  ядра доводить лише QEMU-прог╕н (kernel/qemu-virtio-blk.sh).
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
program wsm_mmio_map_selftest;
uses wsm_mmio_map;

type TTable=array[0..511] of QWord;
var
  Raw:array[0..4*512+511] of QWord;   { запас п╕д вир╕внювання по 4 К╕Б }
  Pml4,Pdpt,Pd,Pt:PQWord;
  W:TMmioWindow; E:TMmioError; Checks,Failures:LongInt;
  RamLo,RamHi:QWord; V,V2:QWord; I:LongInt;

procedure Check(const N:string; Ok:Boolean);
begin Inc(Checks); if Ok then WriteLn('PASS ',N)
  else begin Inc(Failures); WriteLn('FAIL ',N); end; end;

function IsRam(Context:Pointer; Physical,Length:QWord):Boolean; cdecl;
begin
  { Перетин ╕з [RamLo, RamHi). }
  Result:=(Physical<RamHi) and (Physical+Length>RamLo);
end;

procedure Fresh;
var A:PtrUInt;
begin
  FillChar(Raw,SizeOf(Raw),0);
  A:=(PtrUInt(@Raw[0])+4095) and not PtrUInt(4095);
  Pml4:=PQWord(A); Pdpt:=PQWord(A+4096); Pd:=PQWord(A+8192); Pt:=PQWord(A+12288);
  RamLo:=0; RamHi:=QWord(1) shl 30;     { 0..1 Г╕Б це ОЗП }
  { ╤м╕ту╓мо завантажувач: зайнят╕ низьк╕ слоти ядра й к╕лька високих. }
  Pml4[0]:=$1003; Pml4[256]:=$2003; Pml4[510]:=$3003; Pml4[509]:=$4003;
  FillChar(W,SizeOf(W),0);
  if not WsmMmioWindowInit(W,Pml4,Pdpt,Pd,Pt,$7000,$8000,$9000,nil,@IsRam,E) then
  begin WriteLn('FAIL init for fixture ',Ord(E)); Halt(2); end;
end;

begin
  { ---- ╕н╕ц╕ал╕зац╕я ---- }
  Fresh;
  Check('init does not touch live PML4',(Pml4[0]=$1003) and (Pml4[511]=0) and (Pml4[508]=0));
  Check('window is not published before the first map',not W.Ready);
  FillChar(W,SizeOf(W),0);
  Check('init without IsRam is refused',(not WsmMmioWindowInit(W,Pml4,Pdpt,Pd,Pt,$7000,$8000,$9000,nil,nil,E)) and (E=mmeMissingCheck));
  Check('init with misaligned table pointer is refused',
    (not WsmMmioWindowInit(W,Pml4,PQWord(PtrUInt(Pdpt)+8),Pd,Pt,$7000,$8000,$9000,nil,@IsRam,E)) and (E=mmeBadTable));
  Check('init with nil table is refused',
    (not WsmMmioWindowInit(W,nil,Pdpt,Pd,Pt,$7000,$8000,$9000,nil,@IsRam,E)) and (E=mmeBadTable));
  Check('init with zero physical address is refused',
    (not WsmMmioWindowInit(W,Pml4,Pdpt,Pd,Pt,0,$8000,$9000,nil,@IsRam,E)) and (E=mmeBadTable));
  Check('init with unaligned physical address is refused',
    (not WsmMmioWindowInit(W,Pml4,Pdpt,Pd,Pt,$7001,$8000,$9000,nil,@IsRam,E)) and (E=mmeBadTable));
  Check('init with aliasing physical tables is refused',
    (not WsmMmioWindowInit(W,Pml4,Pdpt,Pd,Pt,$7000,$7000,$9000,nil,@IsRam,E)) and (E=mmeBadTable));
  Check('init with physical address over 52 bits is refused',
    (not WsmMmioWindowInit(W,Pml4,Pdpt,Pd,Pt,QWord(1) shl 60,$8000,$9000,nil,@IsRam,E)) and (E=mmeBadTable));

  { ---- в╕дображення ---- }
  Fresh;
  Check('map a 64-bit BAR range above RAM succeeds',WsmMmioWindowMap(W,QWord($800000000)+$14,56,E));
  Check('first free PML4 slot below the occupied ones is chosen (508)',(W.Pml4Index=508) and (W.VirtualBase=QWord($FFFFFE0000000000)));
  Check('PML4 entry points at the PDPT, P|RW only',Pml4[508]=($7000 or 3));
  Check('PDPT[0] points at PD, PD[0] at PT',(Pdpt[0]=($8000 or 3)) and (Pd[0]=($9000 or 3)));
  Check('PTE is the BAR frame with P|RW|PWT|PCD and no NX',Pt[0]=(QWord($800000000) or $1B));
  Check('occupied PML4 slots are untouched',(Pml4[0]=$1003) and (Pml4[256]=$2003) and (Pml4[509]=$4003) and (Pml4[510]=$3003));
  Check('virtual address keeps the offset inside the page',
    WsmMmioWindowVirtual(W,QWord($800000000)+$14,V) and (V=W.VirtualBase+$14));
  Check('unmapped page has no virtual address',not WsmMmioWindowVirtual(W,QWord($800001000),V));
  Check('map is idempotent',WsmMmioWindowMap(W,QWord($800000000)+$100,16,E) and (W.Used=1));
  Check('range spanning two pages maps both',WsmMmioWindowMap(W,QWord($800003FF0),32,E) and (W.Used=3));
  Check('both pages resolve to distinct slots',
    WsmMmioWindowVirtual(W,QWord($800003FF0),V) and WsmMmioWindowVirtual(W,QWord($800004000),V2) and
    (V2<>V) and ((V and $FFF)=$FF0));
  Check('PTEs of the spanning range carry the frames',(Pt[1]=(QWord($800003000) or $1B)) and (Pt[2]=(QWord($800004000) or $1B)));
  Check('the same frame keeps its slot when a second range reuses it',
    WsmMmioWindowMap(W,QWord($800004000),4,E) and (W.Used=3));

  { ---- в╕дмови ---- }
  Fresh;
  Check('range inside RAM is refused',(not WsmMmioWindowMap(W,$1000,16,E)) and (E=mmeIsRam));
  Check('refusal for RAM leaves PML4 untouched',(Pml4[508]=0) and (not W.Ready) and (W.Used=0));
  Check('range straddling the RAM edge is refused',(not WsmMmioWindowMap(W,RamHi-8,16,E)) and (E=mmeIsRam));
  Check('zero length is refused',(not WsmMmioWindowMap(W,$FEE00000,0,E)) and (E=mmeBadRange));
  Check('address overflow is refused',(not WsmMmioWindowMap(W,High(QWord)-3,16,E)) and (E=mmeOverflow));
  Check('physical address above 52 bits is refused',
    (not WsmMmioWindowMap(W,QWord(1) shl 52,16,E)) and (E=mmeBadRange));
  Check('range crossing the 52-bit limit is refused',
    (not WsmMmioWindowMap(W,(QWord(1) shl 52)-8,16,E)) and (E=mmeBadRange));
  Check('a single range larger than the window is refused',
    (not WsmMmioWindowMap(W,QWord($800000000),QWord(WSM_MMIO_SLOTS+1)*4096,E)) and (E=mmeWindowFull));
  Check('failed maps published nothing',(not W.Ready) and (W.Used=0));
  Check('exactly the whole window fits',WsmMmioWindowMap(W,QWord($800000000),QWord(WSM_MMIO_SLOTS)*4096,E) and (W.Used=WSM_MMIO_SLOTS));
  Check('window full: one more page is refused without partial mapping',
    (not WsmMmioWindowMap(W,QWord($900000000),8,E)) and (E=mmeWindowFull) and (W.Used=WSM_MMIO_SLOTS));
  Check('full window still resolves existing pages',WsmMmioWindowVirtual(W,QWord($800000000)+QWord(WSM_MMIO_SLOTS-1)*4096,V));

  Fresh;
  { Ус╕ слоти 272..510 зайнят╕: в╕кну нема де жити. }
  for I:=WSM_MMIO_PML4_FIRST to WSM_MMIO_PML4_LAST do Pml4[I]:=$5003;
  Check('no free PML4 slot is reported',(not WsmMmioWindowMap(W,QWord($800000000),16,E)) and (E=mmeNoFreeSlot));
  Check('no slot: nothing was written into the tables',(Pdpt[0]=0) and (Pd[0]=0) and (Pt[0]=0));

  { Частково в╕дображений д╕апазон не лиша╓ться: коли слот╕в браку╓, не пишемо н╕чого. }
  Fresh;
  Check('first half maps',WsmMmioWindowMap(W,QWord($800000000),QWord(WSM_MMIO_SLOTS-1)*4096,E));
  Check('request needing 2 new slots with 1 free is refused whole',
    (not WsmMmioWindowMap(W,QWord($A00000000),8192,E)) and (W.Used=WSM_MMIO_SLOTS-1) and (Pt[WSM_MMIO_SLOTS-1]=0));

  FillChar(W,SizeOf(W),0);
  Check('uninitialised window is reported',(not WsmMmioWindowMap(W,QWord($800000000),16,E)) and (E=mmeNotInitialized));

  WriteLn('checks=',Checks,' failures=',Failures);
  if Failures=0 then WriteLn('WSM_MMIO_MAP_SELFTEST_OK') else Halt(1);
end.
