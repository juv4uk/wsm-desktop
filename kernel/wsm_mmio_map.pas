{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: вікно відображення MMIO (PCI BAR) у віртуальну пам'ять ядра. Чиста логіка таблиць
  сторінок x86-64 без привілейованих інструкцій.

  Навіщо: завантажувач відображає фізичну пам'ять лише до кінця карти пам'яті UEFI, а BAR
  64-бітного вікна PCI лежить вище. Тому ядро саме відображає потрібні сторінки BAR у власний
  слот PML4, з атрибутами PWT+PCD (strong uncacheable за стандартною PAT) і без NX (щоб не
  залежати від EFER.NXE).

  Модуль не читає CR3 і не знає про пряме відображення: живий PML4 і три сторінки-таблиці
  йому дають викликачі як вказівники плюс фізичні адреси. Тому все перевіряється на хості
  на масивах. Платформа мусить довести, що діапазон не є оперативною пам'яттю (IsRam): це
  відповідальність викликача, бо тут карти пам'яті нема.

  Модуль змінює лише один раніше порожній запис PML4 і лише при першому відображенні.

  Дві межі, закриті навмисно:

  1. Той самий PDPT не публікується вдруге. Publish відмовляє з mmeAlreadyPublished,
     якщо в PML4 (272..510) уже стоїть запис із кадром PdptPhys: інакше два вікна
     ділили б одну PT зі своїми лічильниками Used, і PTE одного затирав би PTE іншого.
  2. IsRam питають про цілі сторінки [First, Last], а не про байти запиту, бо
     відображається завжди ціла сторінка.

  Межа доказу пункту 1, названа чесно: ґард ловить лише ТОЙ САМИЙ PDPT. Вікно зі
  своїм PDPT, але чужими PD/PT, він не ловить і не може: модуль не має відображення
  фізична адреса -> вказівник і не тримає стану про опубліковані вікна, а Init
  перевіряє розбіжність таблиць лише всередині одного вікна. Це лишається на
  викликачеві. У ядрі його немає: EnsureWindow кличе Init рівно один раз під
  WindowFailed/WindowReady, тож другого вікна з чужими PD/PT не виникає.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
unit wsm_mmio_map;

interface

const
  WSM_MMIO_PAGE=4096;
  WSM_MMIO_SLOTS=64;          { сторінок у вікні; одна сторінка-таблиця PT вміщує 512 }
  WSM_MMIO_PML4_FIRST=272;    { скануємо від кінця вниз, не нижче цього індексу }
  WSM_MMIO_PML4_LAST=510;
  WSM_MMIO_PTE_FLAGS=QWord($1B);   { P, RW, PWT, PCD }
  WSM_MMIO_TABLE_FLAGS=QWord($03); { P, RW }
  WSM_MMIO_FRAME_MASK=QWord($000FFFFFFFFFF000);

type
  PQWord=^QWord;
  TMmioError=(mmeNone,mmeBadTable,mmeNoFreeSlot,mmeNotInitialized,
    mmeBadRange,mmeOverflow,mmeIsRam,mmeWindowFull,mmeMissingCheck,mmeNotMapped,
    mmeAlreadyPublished);

  TMmioIsRam=function(Context:Pointer; Physical,Length:QWord):Boolean; cdecl;

  TMmioWindow=record
    Pml4,Pdpt,Pd,Pt:PQWord;
    PdptPhys,PdPhys,PtPhys:QWord;
    Pml4Index:LongWord;
    VirtualBase:QWord;
    Used:LongWord;
    Frames:array[0..WSM_MMIO_SLOTS-1] of QWord;
    CheckContext:Pointer;
    IsRam:TMmioIsRam;
    Ready:Boolean;
  end;
  PMmioWindow=^TMmioWindow;

{ Pml4 це вказівник на живу кореневу таблицю (512 записів), Pdpt/Pd/Pt три окремі
  вирівняні по 4 КіБ нульові сторінки, що ЖИВУТЬ скільки живе ядро, *Phys їхні фізичні
  адреси (з доведеного обходу таблиць, не з припущення). Нічого не пише в Pml4, поки не
  відображено першу сторінку. }
function WsmMmioWindowInit(var W:TMmioWindow; Pml4,Pdpt,Pd,Pt:PQWord;
  PdptPhys,PdPhys,PtPhys:QWord; CheckContext:Pointer; IsRam:TMmioIsRam;
  var Error:TMmioError):Boolean;

{ Відображає всі сторінки [Physical, Physical+Length). Ідемпотентно: уже відображені
  сторінки не дублюються. Відмовляє, якщо діапазон перетинає ОЗП за IsRam. }
function WsmMmioWindowMap(var W:TMmioWindow; Physical,Length:QWord;
  var Error:TMmioError):Boolean;

{ Віртуальна адреса фізичної адреси Physical, якщо її сторінку відображено. }
function WsmMmioWindowVirtual(const W:TMmioWindow; Physical:QWord;
  var Virt:QWord):Boolean;

implementation

function Aligned(P:QWord):Boolean;
begin Aligned:=(P<>0) and ((P and (WSM_MMIO_PAGE-1))=0) and
  ((P and not WSM_MMIO_FRAME_MASK)=0); end;

function WsmMmioWindowInit(var W:TMmioWindow; Pml4,Pdpt,Pd,Pt:PQWord;
  PdptPhys,PdPhys,PtPhys:QWord; CheckContext:Pointer; IsRam:TMmioIsRam;
  var Error:TMmioError):Boolean;
begin
  FillChar(W,SizeOf(W),0); Error:=mmeNone; WsmMmioWindowInit:=False;
  if not Assigned(IsRam) then begin Error:=mmeMissingCheck; Exit; end;
  if (Pml4=nil) or (Pdpt=nil) or (Pd=nil) or (Pt=nil) or
     ((PtrUInt(Pml4) and (WSM_MMIO_PAGE-1))<>0) or
     ((PtrUInt(Pdpt) and (WSM_MMIO_PAGE-1))<>0) or
     ((PtrUInt(Pd) and (WSM_MMIO_PAGE-1))<>0) or
     ((PtrUInt(Pt) and (WSM_MMIO_PAGE-1))<>0) or
     not Aligned(PdptPhys) or not Aligned(PdPhys) or not Aligned(PtPhys) or
     (PdptPhys=PdPhys) or (PdptPhys=PtPhys) or (PdPhys=PtPhys) then
  begin Error:=mmeBadTable; Exit; end;
  { Ті самі три сторінки, але тепер як вказівники: фізичні адреси вище вже
    перевірені на розбіжність, а вказівники - ні. Publish заповнює кожну з них
    через FillChar, тож Pdpt=Pd=Pt давав успіх із вікном, де PDPT[0] містить
    кадр BAR із PTE-прапорцями замість запису таблиці, а Pdpt=Pml4 затирав
    живу кореневу таблицю (512 записів) і все одно повертав успіх. Фізичної
    адреси самої Pml4 модуль не отримує, тож відрізнити її від таблиці інакше
    ніж за вказівником не може. Розбіжність вказівників нічого не звужує для
    правильного викликача: усі чотири сторінки і так мусять бути різні. }
  if (Pml4=Pdpt) or (Pml4=Pd) or (Pml4=Pt) or (Pdpt=Pd) or (Pdpt=Pt) or
     (Pd=Pt) then
  begin Error:=mmeBadTable; Exit; end;
  W.Pml4:=Pml4; W.Pdpt:=Pdpt; W.Pd:=Pd; W.Pt:=Pt;
  W.PdptPhys:=PdptPhys; W.PdPhys:=PdPhys; W.PtPhys:=PtPhys;
  W.CheckContext:=CheckContext; W.IsRam:=IsRam;
  W.Pml4Index:=0; W.Used:=0; W.Ready:=False;
  WsmMmioWindowInit:=True;
end;

{ Складає канонічну адресу зі слота PML4. }
function SlotBase(Index:LongWord):QWord;
begin
  SlotBase:=(QWord(Index) shl 39) or QWord($FFFF000000000000);
end;

function Publish(var W:TMmioWindow; var Error:TMmioError):Boolean;
var I,Found:LongInt;
begin
  Publish:=False; Error:=mmeNone;
  if W.Ready then begin Publish := True; Exit; end;
  { Init пише в W, а не в PML4, тож викликач може ініціалізувати вікно вдруге на
    тих самих таблицях (наприклад, після помилки вище за течією). Тоді пошук
    вільного слота знаходив сусідній слот, публікував у нього той самий PDPT,
    а FillChar нижче обнуляв Pdpt/Pd/Pt - і вже видані WsmMmioWindowVirtual
    адреси починали вказувати на інші сторінки, хоча обидва вікна вважали себе
    справними. Публікація того самого PDPT удруге не потрібна нікому: Unmap
    немає, тож PDPT, який уже стоїть у PML4, належить живому вікну. Ґард ловить
    саме тотожність PDPT; вікно зі своїм PDPT і чужими PD/PT лишається на
    викликачеві - див. межу доказу в шапці модуля. } 
  for I:=WSM_MMIO_PML4_FIRST to WSM_MMIO_PML4_LAST do
    if ((W.Pml4[I] and 1)<>0) and
       ((W.Pml4[I] and WSM_MMIO_FRAME_MASK)=W.PdptPhys) then
    begin Error:=mmeAlreadyPublished; Exit; end;
  Found:=-1;
  for I:=WSM_MMIO_PML4_LAST downto WSM_MMIO_PML4_FIRST do
    if (W.Pml4[I] and 1)=0 then begin Found:=I; Break; end;
  if Found<0 then begin Error:=mmeNoFreeSlot; Exit; end;
  FillChar(W.Pdpt^,WSM_MMIO_PAGE,0);
  FillChar(W.Pd^,WSM_MMIO_PAGE,0);
  FillChar(W.Pt^,WSM_MMIO_PAGE,0);
  W.Pdpt[0]:=(W.PdPhys and WSM_MMIO_FRAME_MASK) or WSM_MMIO_TABLE_FLAGS;
  W.Pd[0]:=(W.PtPhys and WSM_MMIO_FRAME_MASK) or WSM_MMIO_TABLE_FLAGS;
  { Кореневий запис публікуємо останнім: до цього моменту CPU вікна не бачить. }
  W.Pml4[Found]:=(W.PdptPhys and WSM_MMIO_FRAME_MASK) or WSM_MMIO_TABLE_FLAGS;
  W.Pml4Index:=LongWord(Found);
  W.VirtualBase:=SlotBase(LongWord(Found));
  W.Ready:=True;
  Publish:=True;
end;

function FindFrame(const W:TMmioWindow; Frame:QWord; var Slot:LongWord):Boolean;
var I:LongWord;
begin
  Slot:=0; FindFrame:=False;
  if W.Used=0 then Exit;
  for I:=0 to W.Used-1 do
    if W.Frames[I]=Frame then begin Slot:=I; FindFrame := True; Exit; end;
end;

function WsmMmioWindowMap(var W:TMmioWindow; Physical,Length:QWord;
  var Error:TMmioError):Boolean;
var First,Last,Frame,EndPhys,Pages:QWord; Need,I:LongWord; Slot:LongWord;
  Missing:LongWord;
begin
  WsmMmioWindowMap:=False; Error:=mmeNone;
  if (W.Pml4=nil) or not Assigned(W.IsRam) then begin Error:=mmeNotInitialized; Exit; end;
  if Length=0 then begin Error:=mmeBadRange; Exit; end;
  if Physical>High(QWord)-(Length-1) then begin Error:=mmeOverflow; Exit; end;
  EndPhys:=Physical+(Length-1);
  if EndPhys>=(QWord(1) shl 52) then begin Error:=mmeBadRange; Exit; end;
  First:=Physical and WSM_MMIO_FRAME_MASK;
  Last:=EndPhys and WSM_MMIO_FRAME_MASK;
  { IsRam питаємо про цілі сторінки, а не про байти запиту: відображається
    завжди ціла сторінка, тож байтовий запит усередині сторінки, що частково
    лежить в ОЗП, проходив перевірку, і ОЗП ставала доступною з атрибутами
    пристрою (RW, PWT+PCD). Межа 2^52 вище вже пропущена, тож Last+4095 не
    переповнює QWord. Для завантажувача, який будує області посторінково,
    відповідь та сама; суворіше стає лише там, де сторінка справді змішана. }
  if W.IsRam(W.CheckContext,First,(Last-First)+WSM_MMIO_PAGE) then
  begin Error:=mmeIsRam; Exit; end;
  { Кількість сторінок рахуємо в QWord і порівнюємо з межею вікна ДО звуження
    до LongWord. Межа 2^52 вище вже пропущена, тож Pages сягає 2^40, а
    LongWord тримає лише 2^32: діапазон у 2^44 байтів (2^32 сторінок) звужувався
    до 0 і функція повертала успіх, не відобразивши нічого, а 2^44+1 - до 1 і
    відображав лише першу сторінку. Це та сама перевірка, лише до звуження. }
  Pages:=((Last-First) shr 12)+1;
  if Pages>WSM_MMIO_SLOTS then begin Error:=mmeWindowFull; Exit; end;
  Need:=LongWord(Pages);
  { Спершу рахуємо, скільки нових слотів потрібно: частково відображати не будемо. }
  Missing:=0; Frame:=First;
  for I:=1 to Need do
  begin
    if not FindFrame(W,Frame,Slot) then Inc(Missing);
    Frame:=Frame+WSM_MMIO_PAGE;
  end;
  if W.Used+Missing>WSM_MMIO_SLOTS then begin Error:=mmeWindowFull; Exit; end;
  if Missing=0 then begin WsmMmioWindowMap := True; Exit; end;
  if not Publish(W,Error) then Exit;
  Frame:=First;
  for I:=1 to Need do
  begin
    if not FindFrame(W,Frame,Slot) then
    begin
      W.Frames[W.Used]:=Frame;
      W.Pt[W.Used]:=Frame or WSM_MMIO_PTE_FLAGS;
      Inc(W.Used);
    end;
    Frame:=Frame+WSM_MMIO_PAGE;
  end;
  WsmMmioWindowMap:=True;
end;

function WsmMmioWindowVirtual(const W:TMmioWindow; Physical:QWord;
  var Virt:QWord):Boolean;
var Slot:LongWord;
begin
  Virt:=0; WsmMmioWindowVirtual:=False;
  if not W.Ready then Exit;
  { Адреса >= 2^52 фізичною адресою MMIO бути не може: WsmMmioWindowMap вище
    такої не відображає. Без цієї відмови маска нижче відкидала б старші біти,
    і 2^52 + відображена_сторінка знаходила б чужий слот - Resolve у
    wsm_virtio_x86_64 віддав би вказівник на чужу сторінку замість відмови. }
  if Physical>=(QWord(1) shl 52) then Exit;
  if not FindFrame(W,Physical and WSM_MMIO_FRAME_MASK,Slot) then Exit;
  Virt:=W.VirtualBase+(QWord(Slot) shl 12)+(Physical and (WSM_MMIO_PAGE-1));
  WsmMmioWindowVirtual:=True;
end;

end.
