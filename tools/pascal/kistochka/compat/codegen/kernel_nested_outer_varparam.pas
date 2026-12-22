{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вкладена підпрограма дістає var/out-параметр обвідної через статичну ланку.

  Стіна збірки ядра: `kernel/src/wsm.gop_surface.pas` викликає `StorePixel`
  зі вкладеної `One`:

      function WsmGopSurfaceBlitMono(var Surface: TWsmGopSurface; ...): QWord;
      var Color: TWsmGopColor;
        procedure One(AX: LongInt);
        begin
          ...
          StorePixel(Surface, DstX + AX, Y, Color);   ⟨ рядок 316 ⟩
        end;

  `Surface` - це var-параметр обвідної routine, тож у її рамці лежить не
  значення, а вказівник. Кісточка відмовляла `ceUnsupported`: FindOuterSymbol
  брав лише місця `plFrame` (звичайна змінна чи параметр за значенням), а
  посилальні місця лишав поза підмножиною. Через це не кодогенерувалися сім
  модулів ядра: gop_surface, crash_screen, boot_desktop, desktop,
  kernel_input, kernel_irq, scene_bridge.

  Що тепер підтримано (і що перевіряє ця фікстура):

  - вкладена routine читає й пише var-параметр обвідної;
  - передає його далі як `var`-аргумент іншій routine;
  - той самий var-параметр із другого рівня вкладеності;
  - те саме з третього рівня вкладеності (онук -> дід);
  - локальний запис обвідної передається вкладеній як `const`-агрегат;
  - `const`-агрегат обвідної читається, але не пишеться (окрема відмова -
    не тут: тут лише читання).

  Межа, яку фікстура не розширює: місце в чужій рамці, яке не є ні значенням,
  ні вказівником на місце викликача, лишається відмовою.

  Порівнюється весь stdout побайтово й код виходу: FPC і Кісточка мусять дати
  те саме. Якби адреса бралася з чужої рамки, числа розійшлися б. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program kernel_nested_outer_varparam;

type
  TPoint = record
    X, Y: LongInt;
  end;

procedure Bump(var V: LongInt; Delta: LongInt);
begin
  V := V + Delta;
end;

procedure StorePoint(var P: TPoint; const Source: TPoint);
begin
  P.X := Source.X;
  P.Y := Source.Y;
end;

function SumPoint(const P: TPoint): LongInt;
begin
  SumPoint := P.X + P.Y;
end;

procedure Outer(var Total: LongInt; Start: LongInt; var Doubled: LongInt);
var
  Acc: LongInt;
  Pt: TPoint;

  procedure Inner(Step: LongInt);
  var
    Local: LongInt;

    procedure Deepest;
    begin
      { Онук пише var-параметр діда і локальну змінну батька. }
      Bump(Total, 100);
      Local := Local + 1;
    end;

  begin
    Bump(Total, Step);              { var-параметр обвідної як var-аргумент }
    Acc := Acc + Step;              { локальна змінна обвідної }
    Pt.X := Start + Step;           { поле локального запису обвідної }
    Pt.Y := Step;
    Local := Step;
    Deepest;                        { третій рівень }
    Local := Local * 2;
    Doubled := Doubled + Local;     { var-параметр обвідної }
  end;

begin
  Acc := 0;
  Pt.X := 0;
  Pt.Y := 0;
  Doubled := 0;
  Inner(5);
  Inner(7);
  StorePoint(Pt, Pt);
  WriteLn(Total, ' ', Acc, ' ', Doubled, ' ', SumPoint(Pt));
end;

procedure ReadOnlyOuter(var Seen: LongInt);
var
  P: TPoint;

  procedure Look;
  begin
    Seen := SumPoint(P);            { const-агрегат обвідної з вкладеної }
  end;

begin
  P.X := 20;
  P.Y := 22;
  Look;
end;

var
  Total, Doubled, Seen: LongInt;

begin
  Total := 1;
  Outer(Total, 3, Doubled);
  WriteLn(Total, ' ', Doubled);
  ReadOnlyOuter(Seen);
  WriteLn(Seen);
  Halt(0);
end.
