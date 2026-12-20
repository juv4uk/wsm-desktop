{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: в╕кно в╕дображення MMIO (PCI BAR) у в╕ртуальну пам'ять ядра. Чиста лог╕ка таблиць
  стор╕нок x86-64 без прив╕лейованих ╕нструкц╕й.

  Нав╕що: завантажувач в╕добража╓ ф╕зичну пам'ять лише до к╕нця карти пам'ят╕ UEFI, а BAR
  64-б╕тного в╕кна PCI лежить вище. Тому ядро саме в╕добража╓ потр╕бн╕ стор╕нки BAR у власний
  слот PML4, з атрибутами PWT+PCD (strong uncacheable за стандартною PAT) ╕ без NX (щоб не
  залежати в╕д EFER.NXE).

  Модуль не чита╓ CR3 ╕ не зна╓ про пряме в╕дображення: живий PML4 ╕ три стор╕нки-таблиц╕
  йому дають викликач╕ як вказ╕вники плюс ф╕зичн╕ адреси. Тому все перев╕ря╓ться на хост╕
  на масивах. Платформа мусить довести, що д╕апазон не ╓ оперативною пам'яттю (IsRam): це
  в╕дпов╕дальн╕сть викликача, бо тут карти пам'ят╕ нема.

  Модуль зм╕ню╓ лише один ран╕ше порожн╕й запис PML4 ╕ лише при першому в╕дображенн╕.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
unit wsm_mmio_map;

interface

const
  WSM_MMIO_PAGE=4096;
  WSM_MMIO_SLOTS=64;          { стор╕нок у в╕кн╕; одна стор╕нка-таблиця PT вм╕щу╓ 512 }
  WSM_MMIO_PML4_FIRST=272;    { скану╓мо в╕д к╕нця вниз, не нижче цього ╕ндексу }
  WSM_MMIO_PML4_LAST=510;
  WSM_MMIO_PTE_FLAGS=QWord($1B);   { P, RW, PWT, PCD }
  WSM_MMIO_TABLE_FLAGS=QWord($03); { P, RW }
  WSM_MMIO_FRAME_MASK=QWord($000FFFFFFFFFF000);

type
  PQWord=^QWord;
  TMmioError=(mmeNone,mmeBadTable,mmeNoFreeSlot,mmeNotInitialized,
    mmeBadRange,mmeOverflow,mmeIsRam,mmeWindowFull,mmeMissingCheck,mmeNotMapped);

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

{ Pml4 це вказ╕вник на живу кореневу таблицю (512 запис╕в), Pdpt/Pd/Pt три окрем╕
  вир╕внян╕ по 4 К╕Б нульов╕ стор╕нки, що ЖИВУТЬ ск╕льки живе ядро, *Phys ╖хн╕ ф╕зичн╕
  адреси (з доведеного обходу таблиць, не з припущення). Н╕чого не пише в Pml4, поки не
  в╕дображено першу стор╕нку. }
function WsmMmioWindowInit(var W:TMmioWindow; Pml4,Pdpt,Pd,Pt:PQWord;
  PdptPhys,PdPhys,PtPhys:QWord; CheckContext:Pointer; IsRam:TMmioIsRam;
  out Error:TMmioError):Boolean;

{ В╕добража╓ вс╕ стор╕нки [Physical, Physical+Length). ╤демпотентно: уже в╕дображен╕
  стор╕нки не дублюються. В╕дмовля╓, якщо д╕апазон перетина╓ ОЗП за IsRam. }
function WsmMmioWindowMap(var W:TMmioWindow; Physical,Length:QWord;
  out Error:TMmioError):Boolean;

{ В╕ртуальна адреса ф╕зично╖ адреси Physical, якщо ╖╖ стор╕нку в╕дображено. }
function WsmMmioWindowVirtual(const W:TMmioWindow; Physical:QWord;
  out Virt:QWord):Boolean;

implementation

function Aligned(P:QWord):Boolean;
begin Result:=(P<>0) and ((P and (WSM_MMIO_PAGE-1))=0) and
  ((P and not WSM_MMIO_FRAME_MASK)=0); end;

function WsmMmioWindowInit(var W:TMmioWindow; Pml4,Pdpt,Pd,Pt:PQWord;
  PdptPhys,PdPhys,PtPhys:QWord; CheckContext:Pointer; IsRam:TMmioIsRam;
  out Error:TMmioError):Boolean;
begin
  FillChar(W,SizeOf(W),0); Error:=mmeNone; Result:=False;
  if not Assigned(IsRam) then begin Error:=mmeMissingCheck; Exit; end;
  if (Pml4=nil) or (Pdpt=nil) or (Pd=nil) or (Pt=nil) or
     ((PtrUInt(Pml4) and (WSM_MMIO_PAGE-1))<>0) or
     ((PtrUInt(Pdpt) and (WSM_MMIO_PAGE-1))<>0) or
     ((PtrUInt(Pd) and (WSM_MMIO_PAGE-1))<>0) or
     ((PtrUInt(Pt) and (WSM_MMIO_PAGE-1))<>0) or
     not Aligned(PdptPhys) or not Aligned(PdPhys) or not Aligned(PtPhys) or
     (PdptPhys=PdPhys) or (PdptPhys=PtPhys) or (PdPhys=PtPhys) then
  begin Error:=mmeBadTable; Exit; end;
  W.Pml4:=Pml4; W.Pdpt:=Pdpt; W.Pd:=Pd; W.Pt:=Pt;
  W.PdptPhys:=PdptPhys; W.PdPhys:=PdPhys; W.PtPhys:=PtPhys;
  W.CheckContext:=CheckContext; W.IsRam:=IsRam;
  W.Pml4Index:=0; W.Used:=0; W.Ready:=False;
  Result:=True;
end;

{ Склада╓ канон╕чну адресу з╕ слота PML4. }
function SlotBase(Index:LongWord):QWord;
begin
  Result:=(QWord(Index) shl 39) or QWord($FFFF000000000000);
end;

function Publish(var W:TMmioWindow; out Error:TMmioError):Boolean;
var I,Found:LongInt;
begin
  Result:=False; Error:=mmeNone;
  if W.Ready then Exit(True);
  Found:=-1;
  for I:=WSM_MMIO_PML4_LAST downto WSM_MMIO_PML4_FIRST do
    if (W.Pml4[I] and 1)=0 then begin Found:=I; Break; end;
  if Found<0 then begin Error:=mmeNoFreeSlot; Exit; end;
  FillChar(W.Pdpt^,WSM_MMIO_PAGE,0);
  FillChar(W.Pd^,WSM_MMIO_PAGE,0);
  FillChar(W.Pt^,WSM_MMIO_PAGE,0);
  W.Pdpt[0]:=(W.PdPhys and WSM_MMIO_FRAME_MASK) or WSM_MMIO_TABLE_FLAGS;
  W.Pd[0]:=(W.PtPhys and WSM_MMIO_FRAME_MASK) or WSM_MMIO_TABLE_FLAGS;
  { Кореневий запис публ╕ку╓мо останн╕м: до цього моменту CPU в╕кна не бачить. }
  W.Pml4[Found]:=(W.PdptPhys and WSM_MMIO_FRAME_MASK) or WSM_MMIO_TABLE_FLAGS;
  W.Pml4Index:=LongWord(Found);
  W.VirtualBase:=SlotBase(LongWord(Found));
  W.Ready:=True;
  Result:=True;
end;

function FindFrame(const W:TMmioWindow; Frame:QWord; out Slot:LongWord):Boolean;
var I:LongWord;
begin
  Slot:=0; Result:=False;
  if W.Used=0 then Exit;
  for I:=0 to W.Used-1 do
    if W.Frames[I]=Frame then begin Slot:=I; Exit(True); end;
end;

function WsmMmioWindowMap(var W:TMmioWindow; Physical,Length:QWord;
  out Error:TMmioError):Boolean;
var First,Last,Frame,EndPhys:QWord; Need,I:LongWord; Slot:LongWord;
  Missing:LongWord;
begin
  Result:=False; Error:=mmeNone;
  if (W.Pml4=nil) or not Assigned(W.IsRam) then begin Error:=mmeNotInitialized; Exit; end;
  if Length=0 then begin Error:=mmeBadRange; Exit; end;
  if Physical>High(QWord)-(Length-1) then begin Error:=mmeOverflow; Exit; end;
  EndPhys:=Physical+(Length-1);
  if EndPhys>=(QWord(1) shl 52) then begin Error:=mmeBadRange; Exit; end;
  if W.IsRam(W.CheckContext,Physical,Length) then begin Error:=mmeIsRam; Exit; end;
  First:=Physical and WSM_MMIO_FRAME_MASK;
  Last:=EndPhys and WSM_MMIO_FRAME_MASK;
  Need:=LongWord(((Last-First) shr 12)+1);
  if Need>WSM_MMIO_SLOTS then begin Error:=mmeWindowFull; Exit; end;
  { Спершу раху╓мо, ск╕льки нових слот╕в потр╕бно: частково в╕дображати не будемо. }
  Missing:=0; Frame:=First;
  for I:=1 to Need do
  begin
    if not FindFrame(W,Frame,Slot) then Inc(Missing);
    Frame:=Frame+WSM_MMIO_PAGE;
  end;
  if W.Used+Missing>WSM_MMIO_SLOTS then begin Error:=mmeWindowFull; Exit; end;
  if Missing=0 then Exit(True);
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
  Result:=True;
end;

function WsmMmioWindowVirtual(const W:TMmioWindow; Physical:QWord;
  out Virt:QWord):Boolean;
var Slot:LongWord;
begin
  Virt:=0; Result:=False;
  if not W.Ready then Exit;
  if not FindFrame(W,Physical and WSM_MMIO_FRAME_MASK,Slot) then Exit;
  Virt:=W.VirtualBase+(QWord(Slot) shl 12)+(Physical and (WSM_MMIO_PAGE-1));
  Result:=True;
end;

end.
