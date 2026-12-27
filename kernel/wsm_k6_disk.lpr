{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: утиліта тестового диска для QEMU-прогону VirtIO-blk (kernel/qemu-virtio-blk.sh).
  Це інструмент збірки, не частина системи (ADR 0015): запускається лише в CI та на машині
  розробника, інтерфейсу не має.

    wsm_k6_disk make   <файл>             створює 1 МіБ: сектор 0 це кадр WSMB зі scratch-вмістом
    wsm_k6_disk make-raw <файл>           створює 1 МіБ із сектором 0 БЕЗ кадру WSMB (чужий диск)
    wsm_k6_disk verify <файл> <текст>     перевіряє, що сектор 0 це кадр WSMB з таким вмістом
    wsm_k6_disk same   <файл> <файл2>     перевіряє, що перші 512 байтів двох файлів однакові

  Кадр кодує й розбирає той самий wsm_block, що й ядро: тест не має власної копії формату.
  Код виходу 0 лише коли перевірка справді пройшла.
}
{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}
program wsm_k6_disk;

uses
  SysUtils, wsm_block;

const
  DiskBytes = 1024 * 1024;

var
  Mem: array[0..WSM_BLOCK_SIZE - 1] of Byte;   { сектор 0 для кодера кадру }
  SecondSector: array[0..WSM_BLOCK_SIZE - 1] of Byte;

function MemRead(Context: Pointer; Index: QWord; var Buffer: TBlockBuffer): Boolean;
begin
  Result := Index = 0;
  if Result then
    Move(Mem[0], Buffer[0], WSM_BLOCK_SIZE);
end;

function MemWrite(Context: Pointer; Index: QWord; const Buffer: TBlockBuffer): Boolean;
begin
  Result := Index = 0;
  if Result then
    Move(Buffer[0], Mem[0], WSM_BLOCK_SIZE);
end;

function MemFlush(Context: Pointer): Boolean;
begin
  Result := True;
end;

procedure MemDevice(out D: TBlockDevice);
begin
  FillChar(D, SizeOf(D), 0);
  D.BlockCount := 1;
  D.BlockSize := WSM_BLOCK_SIZE;
  D.ReadBlock := @MemRead;
  D.WriteBlock := @MemWrite;
  D.Flush := @MemFlush;
end;

procedure WriteDisk(const Name: string; Framed: Boolean);
var
  F: LongInt;
  Zero: array[0..4095] of Byte;
  D: TBlockDevice;
  Payload: TBlockPayload;
  Text: string;
  Lba1Text: string;
  Err: TBlockError;
  Done, Chunk: LongInt;
  Ok: Boolean;
begin
  FillChar(Mem, SizeOf(Mem), 0);
  FillChar(SecondSector,SizeOf(SecondSector),0);
  FillChar(Zero, SizeOf(Zero), 0);
  if Framed then
  begin
    MemDevice(D);
    FillChar(Payload, SizeOf(Payload), 0);
    Text := 'WSM-K6 SCRATCH INITIAL';
    Move(Text[1], Payload[0], Length(Text));
    if not WsmBlockWrite(D, 0, Payload, Length(Text), Err) then
    begin
      WriteLn('FAIL encode frame err=', Ord(Err));
      Halt(2);
    end;
    Lba1Text:='WSM-K6 LBA1 INITIAL';
    Move(Lba1Text[1],SecondSector[0],Length(Lba1Text));
  end
  else
    Move(PAnsiChar('NOT-A-WSM-DISK: do not overwrite')^, Mem[0], 32);
  F := FileCreate(Name);
  if F < 0 then
  begin
    WriteLn('FAIL cannot create ', Name);
    Halt(2);
  end;
  Ok := FileWrite(F, Mem[0], SizeOf(Mem)) = SizeOf(Mem);
  Done := SizeOf(Mem);
  if Ok and Framed then
  begin
    Ok := FileWrite(F, SecondSector[0], SizeOf(SecondSector)) =
      SizeOf(SecondSector);
    Inc(Done, SizeOf(SecondSector));
  end;
  while Ok and (Done < DiskBytes) do
  begin
    Chunk := SizeOf(Zero) - (Done mod SizeOf(Zero));
    Ok := FileWrite(F, Zero[0], Chunk) = Chunk;
    Done := Done + Chunk;
  end;
  FileClose(F);
  if not Ok then
  begin
    WriteLn('FAIL write ', Name);
    Halt(2);
  end;
  WriteLn('wrote ', Name, ' bytes=', DiskBytes, ' framed=', Framed);
end;

{ Читає Count байтів із початку файла в Buf. Помилку відкриття чи
  короткого читання повертає False, а не винятком: у FPC mode винятків
  немає, тож дескриптор закривається на кожному шляху. }
function ReadSector(const Name: string; var Buf; Count: LongInt): Boolean;
var
  F: LongInt;
begin
  Result := False;
  F := FileOpen(Name, fmOpenRead or fmShareDenyNone);
  if F < 0 then
    Exit;
  Result := FileRead(F, Buf, Count) = Count;
  FileClose(F);
end;

procedure Verify(const Name, Expected: string);
var
  D: TBlockDevice;
  Payload: TBlockPayload;
  Len: LongWord;
  Err: TBlockError;
  Got: string;
begin
  FillChar(Mem, SizeOf(Mem), 0);
  if not ReadSector(Name, Mem[0], SizeOf(Mem)) then
  begin
    WriteLn('FAIL cannot read ', Name);
    Halt(1);
  end;
  MemDevice(D);
  if not WsmBlockRead(D, 0, Payload, Len, Err) then
  begin
    WriteLn('FAIL sector 0 is not a valid WSMB frame err=', Ord(Err));
    Halt(1);
  end;
  SetLength(Got, Len);
  if Len > 0 then
    Move(Payload[0], Got[1], Len);
  if Got <> Expected then
  begin
    WriteLn('FAIL payload is "', Got, '", expected "', Expected, '"');
    Halt(1);
  end;
  WriteLn('PASS sector 0 frame payload = "', Got, '"');
end;

procedure Same(const A, B: string);
var
  X, Y: array[0..WSM_BLOCK_SIZE - 1] of Byte;
begin
  if not ReadSector(A, X[0], SizeOf(X)) then
  begin
    WriteLn('FAIL cannot read ', A);
    Halt(1);
  end;
  if not ReadSector(B, Y[0], SizeOf(Y)) then
  begin
    WriteLn('FAIL cannot read ', B);
    Halt(1);
  end;
  if CompareByte(X[0], Y[0], SizeOf(X)) <> 0 then
  begin
    WriteLn('FAIL sector 0 differs');
    Halt(1);
  end;
  WriteLn('PASS sector 0 identical');
end;

begin
  if (ParamCount = 2) and (ParamStr(1) = 'make') then
    WriteDisk(ParamStr(2), True)
  else if (ParamCount = 2) and (ParamStr(1) = 'make-raw') then
    WriteDisk(ParamStr(2), False)
  else if (ParamCount = 3) and (ParamStr(1) = 'verify') then
    Verify(ParamStr(2), ParamStr(3))
  else if (ParamCount = 3) and (ParamStr(1) = 'same') then
    Same(ParamStr(2), ParamStr(3))
  else
  begin
    WriteLn('usage: wsm_k6_disk make|make-raw <file> | verify <file> <text> | same <a> <b>');
    Halt(64);
  end;
end.
