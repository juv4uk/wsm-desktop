{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6 самотест wsm_mmio_map: вікно відображення MMIO будується на масивах, без жодної
  привілейованої інструкції. Перевіряє біти записів, вибір вільного слота PML4, відмову
  для ОЗП, ідемпотентність, межі й переповнення. Справжнє відображення в живих таблицях
  ядра доводить лише QEMU-прогін (kernel/qemu-virtio-blk.sh).
}
{$mode fpc}{$modeswitch result}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
program wsm_mmio_map_selftest;
uses wsm_mmio_map;

type TTable=array[0..511] of QWord;
var
  Raw:array[0..8*512+511] of QWord;   { запас під вирівнювання по 4 КіБ }
  Pml4,Pdpt,Pd,Pt:PQWord;
  Pdpt2,Pd2,Pt2:PQWord;               { окремий набір таблиць для другого вікна }
  W:TMmioWindow; W2:TMmioWindow; E:TMmioError; Checks,Failures:LongInt;
  RamLo,RamHi:QWord; V,V2,V0:QWord; I:LongInt;

procedure Check(const N:string; Ok:Boolean);
begin Inc(Checks); if Ok then WriteLn('PASS ',N)
  else begin Inc(Failures); WriteLn('FAIL ',N); end; end;

function IsRam(Context:Pointer; Physical,Length:QWord):Boolean; cdecl;
begin
  { Перетин із [RamLo, RamHi). }
  Result:=(Physical<RamHi) and (Physical+Length>RamLo);
end;

procedure Fresh;
var A:PtrUInt;
begin
  FillChar(Raw,SizeOf(Raw),0);
  A:=(PtrUInt(@Raw[0])+4095) and not PtrUInt(4095);
  Pml4:=PQWord(A); Pdpt:=PQWord(A+4096); Pd:=PQWord(A+8192); Pt:=PQWord(A+12288);
  Pdpt2:=PQWord(A+16384); Pd2:=PQWord(A+20480); Pt2:=PQWord(A+24576);
  RamLo:=0; RamHi:=QWord(1) shl 30;     { 0..1 ГіБ це ОЗП }
  { Імітуємо завантажувач: зайняті низькі слоти ядра й кілька високих. }
  Pml4[0]:=$1003; Pml4[256]:=$2003; Pml4[510]:=$3003; Pml4[509]:=$4003;
  FillChar(W,SizeOf(W),0);
  if not WsmMmioWindowInit(W,Pml4,Pdpt,Pd,Pt,$7000,$8000,$9000,nil,@IsRam,E) then
  begin WriteLn('FAIL init for fixture ',Ord(E)); Halt(2); end;
end;

begin
  { ---- ініціалізація ---- }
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
  { Фізичні адреси таблиць уже перевіряються на розбіжність, а вказівники - ні.
    Pdpt=Pd=Pt давало успіх із вікном, де PDPT[0] містить кадр BAR із
    PTE-прапорцями замість запису таблиці; Pdpt=Pml4 затирав живу кореневу
    таблицю і теж повертав успіх. }
  Check('init with aliased table pointers is refused',
    (not WsmMmioWindowInit(W,Pml4,Pdpt,Pdpt,Pdpt,$7000,$8000,$9000,nil,@IsRam,E)) and (E=mmeBadTable));
  Check('init with a table pointer equal to the live PML4 is refused',
    (not WsmMmioWindowInit(W,Pml4,Pml4,Pd,Pt,$7000,$8000,$9000,nil,@IsRam,E)) and (E=mmeBadTable));
  Check('init with a table pointer aliasing Pd is refused',
    (not WsmMmioWindowInit(W,Pml4,Pdpt,Pd,Pd,$7000,$8000,$9000,nil,@IsRam,E)) and (E=mmeBadTable));

  { ---- відображення ---- }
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

  { ---- відмови ---- }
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
  { Адреса >= 2^52 не є фізичною адресою MMIO: маска нижче відкидає старші біти,
    і 2^52 + відображена сторінка інакше знайшла б чужий слот замість відмови.
    Resolve у wsm_virtio_x86_64 передає сюди адресу для читання й запису. }
  Check('virtual address above 52 bits is refused although its low bits are mapped',
    not WsmMmioWindowVirtual(W,QWord($800000000) or (QWord(1) shl 52),V));

  Fresh;
  { Усі слоти 272..510 зайняті: вікну нема де жити. }
  for I:=WSM_MMIO_PML4_FIRST to WSM_MMIO_PML4_LAST do Pml4[I]:=$5003;
  Check('no free PML4 slot is reported',(not WsmMmioWindowMap(W,QWord($800000000),16,E)) and (E=mmeNoFreeSlot));
  Check('no slot: nothing was written into the tables',(Pdpt[0]=0) and (Pd[0]=0) and (Pt[0]=0));

  { Частково відображений діапазон не лишається: коли слотів бракує, не пишемо нічого. }
  Fresh;
  Check('first half maps',WsmMmioWindowMap(W,QWord($800000000),QWord(WSM_MMIO_SLOTS-1)*4096,E));
  Check('request needing 2 new slots with 1 free is refused whole',
    (not WsmMmioWindowMap(W,QWord($A00000000),8192,E)) and (W.Used=WSM_MMIO_SLOTS-1) and (Pt[WSM_MMIO_SLOTS-1]=0));

  { Кількість сторінок рахується в QWord, тож діапазон, у якого вона не влазить
    у LongWord, мусить бути відхилений цілком. 2^44 байтів - це 2^32 сторінок:
    звуження до LongWord дало б 0 (успіх без жодного відображення), а 2^44+1 -
    1 (успіх з однією сторінкою замість 2^32+1). }
  Fresh;
  Check('range whose page count wraps to zero is refused whole',
    (not WsmMmioWindowMap(W,QWord($800000000),QWord(1) shl 44,E)) and
    (E=mmeWindowFull) and (W.Used=0) and (not W.Ready));
  Check('range whose page count wraps to one is refused whole',
    (not WsmMmioWindowMap(W,QWord($800000000),(QWord(1) shl 44)+1,E)) and
    (E=mmeWindowFull) and (W.Used=0) and (not W.Ready));

  { ---- IsRam питається про сторінку, а не про байти ---- }
  { Відображається ціла сторінка, тож і перевіряти треба цілу. Раніше IsRam
    отримував байтовий діапазон запиту, і коли ОЗП закінчувалася всередині
    сторінки, запит у байти поза ОЗП проходив, а сторінка відображалася як
    MMIO (RW, PWT+PCD) - тобто частина ОЗП ставала доступною з атрибутами
    пристрою. }
  Fresh;
  RamHi:=RamHi+100;   { ОЗП закінчується посеред сторінки }
  Check('bytes outside RAM in a partly-RAM page are refused',
    (not WsmMmioWindowMap(W,RamHi+100,16,E)) and (E=mmeIsRam));
  Check('refusal for the partly-RAM page published nothing',
    (Pml4[508]=0) and (not W.Ready) and (W.Used=0));
  Check('the next whole page past the partly-RAM page is mapped',
    WsmMmioWindowMap(W,(RamHi and WSM_MMIO_FRAME_MASK)+WSM_MMIO_PAGE,16,E) and (W.Used=1));

  { ---- повторний Init після успішного відображення ---- }
  { Init пише в W, а не в PML4, тож вікно можна ініціалізувати вдруге на тих
    самих таблицях. Publish тоді брав сусідній вільний слот, публікував у нього
    той самий PDPT, а FillChar обнуляв Pdpt/Pd/Pt: раніше видані
    WsmMmioWindowVirtual адреси починали вказувати на інші сторінки, хоч обидва
    вікна вважали себе справними. }
  Fresh;
  Check('first window publishes its PDPT into slot 508',
    WsmMmioWindowMap(W,QWord($800000000),16,E) and (Pml4[508]=($7000 or 3)));
  Check('virt is issued before the second init',WsmMmioWindowVirtual(W,QWord($800000000),V0));
  Check('re-init on the same tables is accepted by Init itself',
    WsmMmioWindowInit(W2,Pml4,Pdpt,Pd,Pt,$7000,$8000,$9000,nil,@IsRam,E));
  Check('second window is refused at publish: PDPT already published',
    (not WsmMmioWindowMap(W2,QWord($800000000),16,E)) and (E=mmeAlreadyPublished));
  Check('refused second window published nothing',
    (Pml4[507]=0) and (not W2.Ready) and (W2.Used=0));
  { Справжня шкода від другої публікації — не сам зайвий слот, а те, що обидва
    вікна пишуть у ту саму PT зі своїми лічильниками Used: W2.Map іншого кадру
    записав би свій PTE у Pt[0] і тихо перенаправив уже видану адресу W на чуже
    залізо. Тому перевіряємо саме відмову від другого кадру. }
  Check('second window cannot map another frame through the same PDPT',
    (not WsmMmioWindowMap(W2,QWord($900000000),16,E)) and (E=mmeAlreadyPublished) and
    (Pt[0]=(QWord($800000000) or $1B)) and (Pt[1]=0) and (W.Used=1));
  Check('refused second window did not wipe the live tables',
    (Pdpt[0]=($8000 or 3)) and (Pd[0]=($9000 or 3)) and (Pt[0]=(QWord($800000000) or $1B)));
  Check('virt issued before the second init still resolves the same slot',
    WsmMmioWindowVirtual(W,QWord($800000000),V) and (V=V0));

  { ---- контроль проти хибної відмови ---- }
  { Ґард не має забороняти другому вікну жити поруч: зі СВОЇМИ чотирма
    таблицями воно публікується в наступний вільний слот і має власну PT. }
  Fresh;
  Check('first window publishes into slot 508',
    WsmMmioWindowMap(W,QWord($800000000),16,E) and (Pml4[508]=($7000 or 3)));
  Check('a second window with its own tables still publishes',
    WsmMmioWindowInit(W2,Pml4,Pdpt2,Pd2,Pt2,$A000,$B000,$C000,nil,@IsRam,E) and
    WsmMmioWindowMap(W2,QWord($900000000),16,E) and (W2.Pml4Index=507) and
    (Pml4[507]=($A000 or 3)) and (W2.Used=1));
  Check('the two windows keep their own page tables',
    (Pt2[0]=(QWord($900000000) or $1B)) and (Pt[0]=(QWord($800000000) or $1B)) and
    (Pdpt2[0]=($B000 or 3)) and (Pdpt[0]=($8000 or 3)));
  Check('both windows still resolve their own frames',
    WsmMmioWindowVirtual(W,QWord($800000000),V) and
    WsmMmioWindowVirtual(W2,QWord($900000000),V2) and (V<>V2) and
    (W.Pml4Index<>W2.Pml4Index) and (V=W.VirtualBase) and (V2=W2.VirtualBase));

  FillChar(W,SizeOf(W),0);
  Check('uninitialised window is reported',(not WsmMmioWindowMap(W,QWord($800000000),16,E)) and (E=mmeNotInitialized));

  WriteLn('checks=',Checks,' failures=',Failures);
  if Failures=0 then WriteLn('WSM_MMIO_MAP_SELFTEST_OK') else Halt(1);
end.
