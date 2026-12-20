{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  "Комора": ус╕ структури на диску (ADR 0044, docs/KOMORA-FORMAT.md).

  Це ╢ДИНЕ м╕сце, де описано формат: ядро, хостовий ╕нструмент ╕ самотест беруть
  типи зв╕дси, тож специф╕кац╕я не може роз╕йтися з кодом. Модуль без SysUtils ╕ без
  купи: його можна п╕дключати у freestanding-ядро. Хешування й розб╕р окремо (P1).

  Порядок байт╕в на диску: little-endian. Поточн╕ ц╕л╕ формату - x86-64 ╕ wasm32,
  обидв╕ little-endian. Big-endian ц╕л╕ не п╕дтримуються; в╕дпов╕дн╕сть байт╕в
  перев╕ря╓ самотест на ц╕льовому комп╕лятор╕. Умовно╖ комп╕ляц╕╖ в модул╕ нема╓:
  самотест перев╕ря╓ фактичне LE-подання пол╕в у native-зб╕рц╕; нова ц╕ль ма╓ запускати його окремо.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
{$packrecords 1}

unit wsm_komora_types;

interface

uses
  wsm_sha256;

const
  KmBlockSize = 4096;
  KmBlockShift = 12;
  KmHashSize = 32;                 { SHA-256 }
  KmFormatVersion = 1;

  { М╕тки (label): чотири коп╕╖, кожна 16 блок╕в = 128 слот╕в по 512 байт╕в. }
  KmLabelBlocks = 16;
  KmSlotSize = 512;
  KmSlotsPerLabel = 128;
  KmSlotsPerBlock = 8;
  KmFirstDataBlock = 32;           { 2 м╕тки на початку }
  KmTailReservedBlocks = 32;       { 2 м╕тки в к╕нц╕ }
  KmMinTotalBlocks = 256;

  { Вузол дерева хеш╕в: 4096 / 32 }
  KmHashFanout = 128;

  KmDirEntrySize = 256;
  KmDirHeaderSize = 256;
  KmMaxNameLen = 187;
  KmFileHeaderSize = 256;
  KmMaxInlineBytes = KmBlockSize - KmFileHeaderSize;   { 3840 }
  KmIndexHeaderSize = 64;
  KmIndexEntrySize = 96;
  KmRingRecordSize = 128;
  KmMaxTreeLevels = 8;
  KmMaxInlineSymlink = KmMaxInlineBytes;
  KmIndexCapacity = (KmBlockSize - KmIndexHeaderSize) div KmIndexEntrySize;   { 42 }

  { Вид об'╓кта (TKmBlockPtr.Kind, TKmDirEntry.Kind) }
  KmKindNone = 0;
  KmKindDir = 1;
  KmKindFile = 2;
  KmKindSymlink = 3;
  KmKindTable = 4;
  KmKindIndex = 5;
  KmKindHashTree = 6;
  KmKindRings = 7;

  { TKmBlockPtr.Flags }
  KmPtrMerkle = 1;                 { хеш це кор╕нь дерева Меркла по 4 К╕Б }
  KmPtrInline = 2;                 { вм╕ст усередин╕ заголовка }

  { TKmDirEntry.Mode, TKmFileHeader.Mode }
  KmModeExec = 1;

  KmSlotMagic: array[0..7] of Byte = (Ord('K'), Ord('O'), Ord('M'), Ord('O'),
    Ord('R'), Ord('A'), Ord('0'), Ord('0'));
  KmDirMagic: array[0..7] of Byte = (Ord('K'), Ord('O'), Ord('M'), Ord('D'),
    Ord('I'), Ord('R'), Ord('0'), Ord('1'));
  KmFileMagic: array[0..7] of Byte = (Ord('K'), Ord('O'), Ord('M'), Ord('F'),
    Ord('I'), Ord('L'), Ord('E'), Ord('1'));
  KmTableMagic: array[0..7] of Byte = (Ord('K'), Ord('O'), Ord('M'), Ord('T'),
    Ord('A'), Ord('B'), Ord('L'), Ord('1'));
  KmIndexMagic: array[0..7] of Byte = (Ord('K'), Ord('O'), Ord('M'), Ord('I'),
    Ord('D'), Ord('X'), Ord('0'), Ord('1'));

type
  TKmHash = TSha256Digest;

  { Вказ╕вник опису╓ екстент ╕ оч╕куваний хеш. Хеш перев╕ря╓ ц╕л╕сн╕сть
    щодо обраного кореня, але не автентиф╕ку╓ його автора й не нада╓ права доступу.
    Авторизац╕я належить окрем╕й пол╕тиц╕ системи. 64 байти. }
  TKmBlockPtr = packed record
    Offset: QWord;                 {  0: номер блока (4 К╕Б) початку екстента }
    Length: LongWord;              {  8: довжина вм╕сту в байтах }
    Kind: Byte;                    { 12: KmKind* }
    Flags: Byte;                   { 13: KmPtr* }
    Level: Byte;                   { 14: висота п╕ддерева (для ╕ндексу) }
    Reserved: Byte;                { 15: нуль }
    Birth: QWord;                  { 16: покол╕ння, у якому записано }
    Hash: TKmHash;                 { 24: SHA-256 вм╕сту або кор╕нь Меркла }
    Reserved2: QWord;              { 56: нуль }
  end;                             { 64 }

  { Слот кореня покол╕ння: лог╕чний запис 512 байт╕в; атомарн╕сть ф╕зичного запису
    не гаранту╓ться форматом. Читач мусить в╕дкинути слот ╕з хибним хешем. }
  TKmSlot = packed record
    Magic: array[0..7] of Byte;    {   0 }
    Version: LongWord;             {   8 }
    BlockShift: LongWord;          {  12: 12 }
    Generation: QWord;             {  16 }
    TotalBlocks: QWord;            {  24 }
    NextFree: QWord;               {  32: аллокатор-л╕чильник }
    Timestamp: QWord;              {  40: 0 для в╕дтворюваних образ╕в }
    IndexRoot: TKmBlockPtr;        {  48: ╕ндекс пакет╕в }
    RingsRoot: TKmBlockPtr;        { 112: таблиця к╕лець (покол╕нь) }
    VolumeId: array[0..15] of Byte; { 176 }
    Reserved: array[0..287] of Byte; { 192: нул╕ }
    Hash: TKmHash;                 { 480: SHA-256 в╕д байт╕в 0..479 }
  end;                             { 512 }

  { Запис теки: 256 байт╕в, теки в╕дсортован╕ за байтами ╕мен╕. }
  TKmDirEntry = packed record
    Child: TKmBlockPtr;            {  0 }
    Kind: Byte;                    { 64 }
    Mode: Byte;                    { 65: KmModeExec }
    NameLen: Byte;                 { 66: 1..187 }
    Reserved: Byte;                { 67: нуль }
    Name: array[0..KmMaxNameLen] of Byte; { 68..255 }
  end;                             { 256 }

  TKmDirHeader = packed record
    Magic: array[0..7] of Byte;    {  0 }
    Count: LongWord;               {  8 }
    Reserved: LongWord;            { 12 }
    Padding: array[0..239] of Byte; { 16: нул╕ }
  end;                             { 256 }

  { Заголовок файла або символьного посилання (початок блока; вбудований вм╕ст
    ╕де з зм╕щення 256 цього ж блока, до 3840 байт╕в). }
  TKmFileHeader = packed record
    Magic: array[0..7] of Byte;    {  0 }
    Size: QWord;                   {  8: байт╕в вм╕сту }
    Mode: Byte;                    { 16 }
    Flags: Byte;                   { 17: KmPtrInline }
    Reserved: array[0..5] of Byte; { 18 }
    DataBlock: QWord;              { 24: початок безперервного екстента даних, 4 К╕Б вир╕вняно }
    DataBlocks: QWord;             { 32 }
    TreeBlock: QWord;              { 40: початок хеш╕в-листк╕в (р╕вн╕ знизу вгору) }
    TreeLevels: LongWord;          { 48 }
    Reserved2: LongWord;           { 52 }
    Padding: array[0..199] of Byte; { 56: нул╕ }
  end;                             { 256 }

  { Тип╕зована таблиця: масив запис╕в Pascal ф╕ксованого розм╕ру. }
  TKmTableHeader = packed record
    Magic: array[0..7] of Byte;    {  0 }
    RecordSize: LongWord;          {  8 }
    Reserved: LongWord;            { 12 }
    RecordCount: QWord;            { 16 }
    TypeFingerprint: TKmHash;      { 24: SHA-256 в╕д опису пол╕в ╕ SizeOf }
    DataBlock: QWord;              { 56 }
    DataBlocks: QWord;             { 64 }
    TreeBlock: QWord;              { 72 }
    TreeLevels: LongWord;          { 80 }
    Padding: array[0..171] of Byte; { 84: нул╕ }
  end;                             { 256 }

  { Запис таблиц╕ к╕лець (покол╕нь): 128 байт╕в. }
  TKmRingRecord = packed record
    Generation: QWord;             {  0 }
    Timestamp: QWord;              {  8: 0 для в╕дтворюваних образ╕в }
    IndexRoot: TKmBlockPtr;        { 16: кор╕нь ╕ндексу цього покол╕ння }
    Name: array[0..31] of Byte;    { 80: UTF-8, добито нулями }
    Reserved: array[0..15] of Byte; { 112: нул╕ }
  end;                             { 128 }

  { Вузол ╕ндексу пакет╕в (COW B+дерево, ключ ф╕ксований 32 байти). }
  TKmIndexHeader = packed record
    Magic: array[0..7] of Byte;    {  0 }
    Level: Byte;                   {  8: 0 = листок }
    Reserved: Byte;                {  9 }
    Count: Word;                   { 10 }
    Reserved2: LongWord;           { 12 }
    Padding: array[0..47] of Byte; { 16: нул╕ }
  end;                             { 64 }

  TKmIndexEntry = packed record
    Key: TKmHash;                  {  0: хеш NAR пакета (у вузлах глибше, найменший ключ п╕ддерева) }
    Ptr: TKmBlockPtr;              { 32: коренева тека пакета або доч╕рн╕й вузол }
  end;                             { 96 }

implementation

end.
