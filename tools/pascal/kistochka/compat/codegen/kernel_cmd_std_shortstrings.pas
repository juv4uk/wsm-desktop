{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Контракт таблиці команд: сталі короткі рядки в масиві записів.
  Українські написи задані явними UTF-8 байтами: FPC 3.2.2 у чистому
  {$mode fpc} не перетворює Unicode-літерали в поля ShortString під час
  компіляції. Це зберігає точні байти production-рядків і не змінює тест. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_cmd_std_shortstrings;

const
  CommandCount = 14;

type
  TStandardCommand = record
    Id: string[32];
    Spec: string[32];
    Caption: string[64];
    Action: LongInt;
    RibbonMenu: string[16];
    Order: LongInt;
    SeparatorBefore: Boolean;
  end;

const
  Std: array[0..CommandCount - 1] of TStandardCommand = (
    (Id: 'close'; Spec: 'alt+f4';
     Caption: #$D0#$97#$D0#$B0#$D0#$BA#$D1#$80
       #$D0#$B8#$D1#$82#$D0#$B8#$20#$D0
       #$B2#$D1#$96#$D0#$BA#$D0#$BD#$D0
       #$BE; Action: 0;
     RibbonMenu: #$D0#$A4#$D0#$B0#$D0#$B9#$D0#$BB; Order: 100;
     SeparatorBefore: True),
    (Id: 'zoom'; Spec: 'super+up';
     Caption: #$D0#$A0#$D0#$BE#$D0#$B7#$D0#$B3
       #$D0#$BE#$D1#$80#$D0#$BD#$D1#$83
       #$D1#$82#$D0#$B8; Action: 1;
     RibbonMenu: #$D0#$92#$D1#$96#$D0#$BA#$D0#$BD
       #$D0#$BE; Order: 10;
     SeparatorBefore: False),
    (Id: 'next-window'; Spec: 'alt+tab';
     Caption: #$D0#$9D#$D0#$B0#$D1#$81#$D1#$82
       #$D1#$83#$D0#$BF#$D0#$BD#$D0#$B5
       #$20#$D0#$B2#$D1#$96#$D0#$BA#$D0
       #$BD#$D0#$BE; Action: 2;
     RibbonMenu: #$D0#$92#$D1#$96#$D0#$BA#$D0#$BD
       #$D0#$BE; Order: 20;
     SeparatorBefore: False),
    (Id: 'menu'; Spec: 'f10';
     Caption: #$D0#$9C#$D0#$B5#$D0#$BD#$D1#$8E; Action: 3;
     RibbonMenu: ''; Order: 0;
     SeparatorBefore: False),
    (Id: 'dock'; Spec: 'super';
     Caption: #$D0#$94#$D0#$BE#$D0#$BA; Action: 4;
     RibbonMenu: ''; Order: 0;
     SeparatorBefore: False),
    (Id: 'quit'; Spec: '';
     Caption: #$D0#$92#$D0#$B8#$D0#$B9#$D1#$82
       #$D0#$B8; Action: 5;
     RibbonMenu: ''; Order: 0;
     SeparatorBefore: False),
    (Id: 'attention'; Spec: 'ctrl+alt+del';
     Caption: #$D0#$A3#$D0#$B2#$D0#$B0#$D0#$B3
       #$D0#$B0#$2E#$2E#$2E; Action: 6;
     RibbonMenu: #$D0#$92#$D1#$96#$D0#$BA#$D0#$BD
       #$D0#$BE; Order: 30;
     SeparatorBefore: True),
    (Id: 'task-manager'; Spec: 'ctrl+shift+esc';
     Caption: #$D0#$94#$D0#$B8#$D1#$81#$D0#$BF
       #$D0#$B5#$D1#$82#$D1#$87#$D0#$B5
       #$D1#$80#$20#$D0#$B7#$D0#$B0#$D0
       #$B2#$D0#$B4#$D0#$B0#$D0#$BD#$D1
       #$8C; Action: 7;
     RibbonMenu: ''; Order: 0;
     SeparatorBefore: False),
    (Id: 'files'; Spec: 'super+e';
     Caption: #$D0#$9A#$D0#$BE#$D0#$BC#$D0#$B0
       #$D0#$BD#$D0#$B4#$D0#$B5#$D1#$80; Action: 8;
     RibbonMenu: ''; Order: 0;
     SeparatorBefore: False),
    (Id: 'screen'; Spec: '';
     Caption: #$D0#$95#$D0#$BA#$D1#$80#$D0#$B0
       #$D0#$BD; Action: 9;
     RibbonMenu: ''; Order: 0;
     SeparatorBefore: False),
    (Id: 'settings'; Spec: '';
     Caption: #$D0#$9D#$D0#$B0#$D0#$BB#$D0#$B0
       #$D1#$88#$D1#$82#$D1#$83#$D0#$B2
       #$D0#$B0#$D0#$BD#$D0#$BD#$D1#$8F; Action: 10;
     RibbonMenu: ''; Order: 0;
     SeparatorBefore: False),
    (Id: 'home-view'; Spec: '';
     Caption: #$D0#$A1#$D1#$82#$D1#$96#$D0#$BB
       #$20#$D0#$BD#$D0#$B0#$20#$D0#$BC
       #$D1#$96#$D1#$81#$D1#$86#$D0#$B5; Action: 11;
     RibbonMenu: #$D0#$92#$D1#$96#$D0#$BA#$D0#$BD
       #$D0#$BE; Order: 40;
     SeparatorBefore: False),
    (Id: 'dashboard'; Spec: '';
     Caption: #$D0#$A9#$D0#$B8#$D1#$82#$D0#$BE
       #$D0#$BA; Action: 12;
     RibbonMenu: ''; Order: 0;
     SeparatorBefore: False),
    (Id: 'action-search'; Spec: 'ctrl+shift+p';
     Caption: #$D0#$97#$D0#$BD#$D0#$B0#$D0#$B9
       #$D1#$82#$D0#$B8#$20#$D0#$B4#$D1
       #$96#$D1#$8E#$2E#$2E#$2E; Action: 13;
     RibbonMenu: #$D0#$92#$D1#$96#$D0#$BA#$D0#$BD
       #$D0#$BE; Order: 50;
     SeparatorBefore: False)
  );

function StandardAt(Index: LongInt): TStandardCommand;
begin
  if (Index < 0) or (Index >= CommandCount) then
  begin
    StandardAt := Std[0];
    StandardAt.Action := -1;
    Exit;
  end;
  StandardAt := Std[Index];
end;

function StandardCaption(Index: LongInt): string;
var
  C: TStandardCommand;
begin
  if (Index < 0) or (Index >= CommandCount) then
    Exit('');
  C := StandardAt(Index);
  StandardCaption := C.Caption;
end;

var
  I: LongInt;
  C: TStandardCommand;
begin
  for I := 0 to CommandCount - 1 do
  begin
    C := StandardAt(I);
    Write(C.Id, '|');
    Write(C.Spec, '|');
    Write(C.Caption, '|');
    Write(C.Action, '|');
    Write(C.RibbonMenu, '|');
    Write(C.Order, '|');
    if C.SeparatorBefore then
      Write('1')
    else
      Write('0');
    WriteLn;
  end;
  if StandardCaption(0) <> #$D0#$97#$D0#$B0#$D0#$BA#$D1#$80
       #$D0#$B8#$D1#$82#$D0#$B8#$20#$D0
       #$B2#$D1#$96#$D0#$BA#$D0#$BD#$D0
       #$BE then
    Halt(1);
  if StandardCaption(7) <> #$D0#$94#$D0#$B8#$D1#$81#$D0#$BF
       #$D0#$B5#$D1#$82#$D1#$87#$D0#$B5
       #$D1#$80#$20#$D0#$B7#$D0#$B0#$D0
       #$B2#$D0#$B4#$D0#$B0#$D0#$BD#$D1
       #$8C then
    Halt(2);
  if StandardCaption(CommandCount) <> '' then
    Halt(3);
end.
