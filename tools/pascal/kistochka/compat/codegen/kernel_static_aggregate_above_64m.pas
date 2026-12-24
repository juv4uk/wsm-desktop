{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Статичний агрегат, більший за 64 МБ: пул арен звіту Кісточки.

  Межа MaxStaticAggregate була 64 МБ, а kistochka_kernel_report.pas тримає
  32 арени AST по 3 670 028 байтів - 117 440 896 разом, тож звіт не
  генерувався: ceTooLarge приходив на оголошенні типу, а не на значенні.
  У .bss ці байти нічого не коштують на диску - сегмент має p_filesz = 0,
  нулі дає ядро, - тому межа тут про пам'ять, а не про розмір зображення.
  Тепер межа 256 МБ, і Кісточка приймає той самий пул, що й FPC.
  Перевіряємо і першу, і останню арену: rep stosq на старті мусить
  занулити весь пул, а не тільки його початок. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program kernel_static_aggregate_above_64m;

const
  NodesPerArena = 65536;
  Arenas = 32;

type
  TNode = record
    Kind, StartOffset, EndOffset, Parent, FirstChild, LastChild,
    NextSibling: LongInt;
    Value: QWord;
    OperatorCode, ResolvedSymbolId, ExportNameOffset, ExportNameLength: LongInt;
  end;
  TArena = record
    Nodes: array[0..NodesPerArena - 1] of TNode;
    Count, SourceLength, ErrorCode: LongInt;
  end;
  TArenaPool = array[0..Arenas - 1] of TArena;

var
  Pool: TArenaPool;
begin
  if Pool[0].Nodes[0].Value <> 0 then
    Halt(1);
  if Pool[Arenas - 1].Nodes[NodesPerArena - 1].Value <> 0 then
    Halt(2);
  Pool[0].Count := 3;
  Pool[Arenas - 1].Count := 4;
  Pool[Arenas - 1].Nodes[NodesPerArena - 1].Value := 11;
  Pool[0].Nodes[0].Value := 31;
  if Pool[0].Count + Pool[Arenas - 1].Count <> 7 then
    Halt(3);
  if Pool[0].Nodes[0].Value + Pool[Arenas - 1].Nodes[NodesPerArena - 1].Value <> 42 then
    Halt(4);
  Halt(42);
end.
