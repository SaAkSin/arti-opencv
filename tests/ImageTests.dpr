{ Tests ArtiOpenCV.Images with the files of tests/images, whose directory it is given. It needs only Free Pascal and the
  library, whose directory ARTI_OPENCV names. }
program ImageTests;

{$mode delphi}{$H+}
{$ifdef MSWINDOWS}{$APPTYPE CONSOLE}{$endif}

uses
  {$ifdef UNIX}cthreads, cwstring,{$endif}
  SysUtils, Types, Classes, Math, ArtiOpenCV.Lib, ArtiOpenCV.Images;

const
  { "Hello, Arti Studio" in Korean }
  Greeting = #$EC#$95#$88#$EB#$85#$95#$ED#$95#$98#$EC#$84#$B8#$EC#$9A#$94', '#$EC#$95#$84#$EB#$9D#$A0' ' +
    #$EC#$8A#$A4#$ED#$8A#$9C#$EB#$94#$94#$EC#$98#$A4;

var
  Failures: Integer = 0;
  Dir, DivisionAtStart: string;

{ Which exception a division by zero raises, or its result }
function Division: string;
var
  Zero: Double;
begin
  Zero := 0;
  try
    Result := FloatToStr(1 / Zero);
  except
    on E: Exception do
      Result := E.ClassName;
  end;
end;

procedure Check(const Name: string; Good: Boolean; const Found: string = '');
begin
  if Good then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name, ' ', Found);
    Inc(Failures);
  end;
end;

procedure CheckText(const Name, Wanted, Found: string);
begin
  Check(Name, Wanted = Found, '"' + Found + '" instead of "' + Wanted + '"');
end;

procedure CheckNumber(const Name: string; Wanted, Found: Double; Room: Double = 0);
begin
  Check(Name, Abs(Wanted - Found) <= Room, Format('%g instead of %g', [Found, Wanted]));
end;

{ A gray image in the binary PGM format }
function LoadPgm(const Name: string): TCvImage;
var
  Stream: TMemoryStream;
  Place, W, H: Integer;

  function Next: string;
  var
    C: AnsiChar;
  begin
    Result := '';
    repeat
      C := PAnsiChar(Stream.Memory)[Place];
      Inc(Place);
      if C <= ' ' then Break;
      Result := Result + C;
    until False;
  end;

begin
  Stream := TMemoryStream.Create;
  try
    Stream.LoadFromFile(Dir + Name);
    Place := 0;
    if Next <> 'P5' then
      raise Exception.Create(Name + ' is not a PGM file.');
    W := StrToInt(Next);
    H := StrToInt(Next);
    Next;
    Result := TCvImage.Create(PByte(Stream.Memory) + Place, W, H, cpGray);
  finally
    Stream.Free;
  end;
end;

{ One color with alpha }
function Plain(W, H: Integer; Color: Cardinal): TCvImage;
var
  Pixels: array of Cardinal;
  I: Integer;
begin
  Pixels := nil;
  SetLength(Pixels, W * H);
  for I := 0 to High(Pixels) do
    Pixels[I] := Color;
  Result := TCvImage.Create(@Pixels[0], W, H, cpBGRA);
end;

{ Black on the left and white on the right, from X }
function Halves(W, H, X: Integer; Dark: Byte = 0; Bright: Byte = 255): TCvImage;
var
  Pixels: TBytes;
  I: Integer;
begin
  Pixels := nil;
  SetLength(Pixels, W * H);
  for I := 0 to High(Pixels) do
    if I mod W < X then
      Pixels[I] := Dark
    else
      Pixels[I] := Bright;
  Result := TCvImage.Create(@Pixels[0], W, H, cpGray);
end;

{ Alpha, red, green, blue }
function PixelOf(Image: TCvImage; X, Y: Integer): Cardinal;
var
  Pixels: TBytes;
begin
  Pixels := Image.Store(cpBGRA);
  Result := PCardinal(@Pixels[(Y * Image.Width + X) * 4])^;
end;

procedure CheckPixel(const Name: string; Image: TCvImage; X, Y: Integer; Wanted: Cardinal; Room: Integer = 0);
var
  Found: Cardinal;
  I: Integer;
  Good: Boolean;
begin
  Found := PixelOf(Image, X, Y);
  Good := True;
  for I := 0 to 3 do
    Good := Good and (Abs(Integer(Found shr (I * 8) and 255) - Integer(Wanted shr (I * 8) and 255)) <= Room);
  Check(Name, Good, Format('%.8x instead of %.8x', [Found, Wanted]));
end;

{ How far the darkest and the brightest are apart }
function RangeOf(Image: TCvImage): Integer;
var
  Value, Low, High: Byte;
begin
  Low := 255;
  High := 0;
  for Value in Image.Store(cpGray) do
  begin
    Low := Min(Low, Value);
    High := Max(High, Value);
  end;
  Result := High - Low;
end;

procedure TestPixels;
const
  { Two rows of two pixels in blue, green, red, with a gap of two bytes }
  Rows: array[0..15] of Byte = (1, 2, 3, 4, 5, 6, 99, 99, 7, 8, 9, 10, 11, 12, 99, 99);
var
  Image, Other: TCvImage;
  Bytes: TBytes;
  Large: array[0..19] of Byte;
begin
  Image := TCvImage.Create(@Rows[0], 2, 2, cpBGR, 8);
  Check('no alpha', not Image.HasAlpha and not Image.IsGray);
  CheckPixel('second row', Image, 1, 1, $FF0C0B0A);
  Bytes := Image.Store(cpBGR);
  Check('without the gap', (Length(Bytes) = 12) and (Bytes[6] = 7));
  FillChar(Large, SizeOf(Large), 77);
  Image.Store(@Large[0], cpBGRX, 10);
  Check('with a gap', (Large[3] = 255) and (Large[8] = 77) and (Large[10] = 7) and (Large[18] = 77));
  Other := Image.Copy;
  Other.Turn(ctRotateRight);
  CheckPixel('rotated to the right', Other, 0, 0, $FF090807);
  Other.Turn(ctRotateLeft);
  Other.Turn(ctFlipHorizontal);
  CheckPixel('flipped', Other, 0, 0, $FF060504);
  Other.Crop(Rect(1, 1, 2, 2));
  Check('cropped', (Other.Width = 1) and (Other.Height = 1));
  CheckPixel('cropped pixel', Other, 0, 0, $FF090807);
  CheckPixel('the original stays', Image, 0, 0, $FF030201);
  Other.Free;
  Image.Free;

  Image := Plain(4, 4, $80FF0000);
  Check('alpha', Image.HasAlpha);
  CheckPixel('red with alpha', Image, 2, 2, $80FF0000);
  Image.Gray;
  Check('gray', Image.IsGray);
  CheckPixel('gray of red', Image, 2, 2, $804C4C4C);
  Image.Invert;
  CheckPixel('inverted, but not the alpha', Image, 2, 2, $80B3B3B3);
  Image.Free;
end;

procedure TestFilters;
var
  Image: TCvImage;
  Kind: TCvBlur;
  Found: Double;
  I: Integer;
  Pixels: array[0..9, 0..9] of Cardinal;
begin
  Image := Plain(8, 8, $FF804020);
  Image.Adjust(10);
  CheckPixel('brighter', Image, 0, 0, $FF8A4A2A, 1);
  Image.Adjust(0, 1, 0);
  CheckPixel('no saturation', Image, 0, 0, $FF595959, 2);
  Image.Free;
  Image := Plain(8, 8, $FFC04020);
  Image.Adjust(0, 2);
  CheckPixel('more contrast', Image, 0, 0, $FFFF0100, 2);
  Image.Free;

  for Kind := Low(TCvBlur) to High(TCvBlur) do
  begin
    Image := Halves(40, 40, 20);
    Image.Blur(Kind, 3);
    if Kind in [cbBox, cbGaussian] then
      Check('soft edge ' + IntToStr(Ord(Kind)), InRange(PixelOf(Image, 20, 20) and 255, 130, 200))
    else
      CheckPixel('sharp edge ' + IntToStr(Ord(Kind)), Image, 20, 20, $FFFFFFFF, 1);
    CheckPixel('far from the edge', Image, 2, 20, $FF000000);
    Image.Free;
  end;

  { Transparent green must not get into the red. }
  for I := 0 to 99 do
    if I mod 10 < 5 then
      Pixels[I div 10, I mod 10] := $FFFF0000
    else
      Pixels[I div 10, I mod 10] := $0000FF00;
  Image := TCvImage.Create(@Pixels, 10, 10, cpBGRA);
  Image.Blur(cbGaussian, 2);
  Check('blurred alpha', InRange(PixelOf(Image, 4, 5) shr 24, 100, 230));
  Check('no color of transparent pixels', PixelOf(Image, 4, 5) and $FFFFFF = $FF0000);
  Image.Resize(5, 5);
  Check('resized with alpha', Image.HasAlpha and (PixelOf(Image, 2, 2) and $FFFFFF = $FF0000));
  Image.Free;

  Image := Halves(40, 40, 20, 100, 150);
  Image.Sharpen(2);
  Check('sharper', (PixelOf(Image, 19, 20) and 255 < 95) and (PixelOf(Image, 20, 20) and 255 > 155));
  Image.Free;

  Image := Halves(40, 40, 20);
  Image.Edges(50, 150);
  Check('a line', (PixelOf(Image, 19, 20) or PixelOf(Image, 20, 20)) = $FFFFFFFF);
  CheckPixel('no line', Image, 5, 20, $FF000000);
  Image.Free;

  Image := Halves(40, 40, 20, 90, 160);
  Found := Image.Threshold;
  Check('found level', InRange(Found, 90, 159), FloatToStr(Found));
  CheckPixel('below', Image, 0, 0, $FF000000);
  CheckPixel('above', Image, 39, 0, $FFFFFFFF);
  Image.Free;
  Image := Halves(40, 40, 20, 90, 160);
  Image.Threshold(170);
  CheckPixel('fixed level', Image, 39, 0, $FF000000);
  Image.Free;

  Image := Halves(41, 41, 20, 200, 120);
  Image.AdaptiveThreshold(3, 10);
  CheckPixel('adaptive, dark area', Image, 35, 20, $FFFFFFFF);
  CheckPixel('adaptive, beside the bright one', Image, 20, 20, $FF000000);
  Image.Free;

  Image := Halves(40, 40, 20);
  Image.Morph(cmErode, 2);
  CheckPixel('dark grows', Image, 21, 20, $FF000000);
  Image.Morph(cmDilate, 2);
  CheckPixel('and back', Image, 20, 20, $FFFFFFFF);
  Image.Free;

  Image := LoadPgm('korean.pgm');
  Image.Adjust(0, 0.2);
  Check('weak contrast', RangeOf(Image) < 60, IntToStr(RangeOf(Image)));
  Image.Equalize(40);
  Check('equalized', RangeOf(Image) > 100, IntToStr(RangeOf(Image)));
  Image.Free;
  Image := Plain(64, 64, $FF3060C0);
  Image.Equalize;
  Check('equalized color', not Image.IsGray);
  Image.Free;

  Image := Plain(400, 200, $FF3060C0);
  Image.Fit(100, 100);
  Check('fits', (Image.Width = 100) and (Image.Height = 50));
  CheckPixel('same color', Image, 50, 25, $FF3060C0);
  Image.Fit(1000, 0);
  Check('not larger', Image.Width = 100);
  Image.Resize(300, 300);
  Check('larger when asked for', (Image.Width = 300) and (Image.Height = 300));
  Image.Free;

  { Large enough for the threads of OpenCV and all its vector code }
  Image := Plain(2000, 1500, $FF3060C0);
  for Kind := Low(TCvBlur) to High(TCvBlur) do
    Image.Blur(Kind, 4);
  Image.Sharpen(3);
  Image.Adjust(0, 1, 1.0001);
  Image.Turn(ctRotateRight);
  CheckPixel('large image', Image, 700, 1000, $FF3060C0, 1);
  Image.Free;
end;

{ All texts, sorted }
function TextsOf(const Codes: TArray<TCvCode>): string;
var
  List: TStringList;
  Code: TCvCode;
begin
  List := TStringList.Create;
  try
    for Code in Codes do
      List.Add(Code.Text);
    List.Sort;
    List.LineBreak := '|';
    Result := List.Text;
  finally
    List.Free;
  end;
end;

procedure TestCodes;
var
  Image: TCvImage;
  Codes: TArray<TCvCode>;
  Code: TCvCode;
begin
  Image := LoadPgm('korean.pgm');
  Codes := Image.FindQRCodes;
  CheckNumber('one code', 1, Length(Codes));
  if Length(Codes) = 1 then
  begin
    CheckText('Korean', Greeting, Codes[0].Text);
    Check('read', Codes[0].IsRead);
    { It starts at 50 and 30, and has a white border of 20. }
    CheckNumber('left', 70, Codes[0].Corners[0].X, 3);
    CheckNumber('top', 50, Codes[0].Corners[0].Y, 3);
    CheckNumber('left of the bounds', 70, Codes[0].Bounds.Left, 3);
    Check('clockwise', (Codes[0].Corners[1].X > 150) and (Codes[0].Corners[2].Y > 130) and
      (Codes[0].Corners[3].X < 80));
    { The upper left corner goes with the code. }
    Image.Turn(ctRotateRight);
    Codes := Image.FindQRCodes;
    CheckText('turned', Greeting + '|', TextsOf(Codes));
  end;
  Image.Free;

  Image := LoadPgm('several.pgm');
  Codes := Image.FindQRCodes;
  CheckText('several', '0123456789|ARTI STUDIO|https://packages.artgrammer.co.kr|', TextsOf(Codes));
  Image.Free;

  Image := LoadPgm('tilted.pgm');
  CheckText('tilted', 'https://packages.artgrammer.co.kr|', TextsOf(Image.FindQRCodes));
  Image.Free;

  Image := Plain(300, 300, $FFFFFFFF);
  CheckNumber('no code', 0, Length(Image.FindQRCodes));
  Image.Free;
  Image := Plain(5, 5, $FFFFFFFF);
  CheckNumber('tiny image', 0, Length(Image.FindQRCodes));
  Image.Free;
  for Code in Codes do
    Check('all read', Code.IsRead);
end;

type
  TBad = (bdEmpty, bdRadius, bdMedian, bdEdges, bdLevel, bdSize, bdCrop, bdContrast);

procedure TestErrors;
const
  Names: array[TBad] of string = ('empty', 'radius', 'median', 'edges', 'level', 'size', 'crop', 'contrast');
var
  Bad: TBad;
  Image, Other: TCvImage;
  Message: string;
begin
  for Bad := Low(TBad) to High(TBad) do
  begin
    Image := Halves(20, 10, 5);
    Message := '';
    try
      case Bad of
        bdEmpty:
          begin
            Other := TCvImage.Create(nil, 0, 0, cpBGR);
            Other.Free;
          end;
        bdRadius: Image.Blur(cbBox, 0);
        bdMedian: Image.Blur(cbMedian, 500);
        bdEdges: Image.Edges(100, 50);
        bdLevel: Image.Threshold(-5);
        bdSize: Image.Resize(0, 5);
        bdCrop: Image.Crop(Rect(10, 0, 21, 5));
        bdContrast: Image.Adjust(0, -1);
      end;
    except
      on E: EOpenCV do
        Message := E.Message;
    end;
    Check('error: ' + Names[Bad], Length(Message) > 10, Message);
    CheckPixel('unchanged after ' + Names[Bad], Image, 19, 9, $FFFFFFFF);
    Image.Free;
  end;
end;

type
  TWorker = class(TThread)
  public
    Good: Boolean;
    procedure Execute; override;
  end;

procedure TWorker.Execute;
var
  Image: TCvImage;
  Round: Integer;
begin
  Good := True;
  for Round := 1 to 5 do
  begin
    Image := LoadPgm('korean.pgm');
    try
      Image.Blur(cbGaussian, 1);
      Good := Good and (TextsOf(Image.FindQRCodes) = Greeting + '|');
    finally
      Image.Free;
    end;
  end;
end;

procedure TestThreads;
var
  Workers: array[0..3] of TWorker;
  Worker: TWorker;
  I: Integer;
begin
  for I := 0 to High(Workers) do
    Workers[I] := TWorker.Create(False);
  for Worker in Workers do
  begin
    Worker.WaitFor;
    Check('thread', Worker.Good and (Worker.FatalException = nil));
    Worker.Free;
  end;
end;

var
  Problem: string;
begin
  Dir := IncludeTrailingPathDelimiter(ParamStr(1));
  DivisionAtStart := Division;
  if not HasOpenCV(Problem) then
  begin
    WriteLn('FAIL ', Problem);
    Halt(1);
  end;
  CheckText('version', '5.1.0', OpenCVVersion);
  Check('build information', Pos('General configuration for OpenCV', OpenCVBuildInformation) > 0);
  CheckText('division by zero after opening', DivisionAtStart, Division);
  TestPixels;
  CheckText('division by zero after a call', DivisionAtStart, Division);
  TestFilters;
  TestCodes;
  TestErrors;
  TestThreads;
  CheckText('division by zero as before', DivisionAtStart, Division);
  if Failures > 0 then
  begin
    WriteLn(Failures, ' failed');
    Halt(1);
  end;
  WriteLn('All tests passed.');
end.
