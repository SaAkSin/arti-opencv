unit ComponentsTest;

interface

uses
  SysUtils, Types, Classes, TestFramework, Vcl.Graphics, Vcl.Imaging.pngimage,
  ArtiOpenCV.Lib, ArtiOpenCV.Images, ArtiOpenCV.Components;

type
  TComponentsTest = class(TTestCase)
  private
    function Load(const Name: string): TBitmap;
    function Plain(Color: Cardinal; Format: TAlphaFormat): TBitmap;
    function Pixel(Bitmap: TBitmap; X, Y: Integer): Cardinal;
  published
    procedure TestDefaults;
    procedure TestFilter;
    procedure TestEveryFilter;
    procedure TestSource;
    procedure TestAlpha;
    procedure TestEmpty;
    procedure TestDetector;
    procedure TestSmallerSearch;
    procedure TestMark;
    procedure TestForm;
  end;

implementation

{ A gray image in the binary PGM format }
function TComponentsTest.Load(const Name: string): TBitmap;
var
  Stream: TBytesStream;
  Place, W, H, X, Y: Integer;
  Line: PByte;

  function Next: string;
  begin
    Result := '';
    while Stream.Bytes[Place] > 32 do
    begin
      Result := Result + Chr(Stream.Bytes[Place]);
      Inc(Place);
    end;
    Inc(Place);
  end;

begin
  Result := TBitmap.Create;
  Stream := TBytesStream.Create;
  try
    Stream.LoadFromFile(IncludeTrailingPathDelimiter(GetEnvironmentVariable('ARTI_OPENCV_IMAGES')) + Name);
    Place := 0;
    CheckEquals('P5', Next);
    W := StrToInt(Next);
    H := StrToInt(Next);
    Next;
    Result.PixelFormat := pf24bit;
    Result.SetSize(W, H);
    for Y := 0 to H - 1 do
    begin
      Line := Result.ScanLine[Y];
      for X := 0 to W - 1 do
        FillChar(Line[X * 3], 3, Stream.Bytes[Place + Y * W + X]);
    end;
  finally
    Stream.Free;
  end;
end;

function TComponentsTest.Plain(Color: Cardinal; Format: TAlphaFormat): TBitmap;
var
  X, Y: Integer;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.AlphaFormat := Format;
  Result.SetSize(40, 20);
  for Y := 0 to 19 do
    for X := 0 to 39 do
      PCardinal(PByte(Result.ScanLine[Y]) + X * 4)^ := Color;
end;

function TComponentsTest.Pixel(Bitmap: TBitmap; X, Y: Integer): Cardinal;
begin
  Check(Bitmap.PixelFormat = pf32bit, 'format');
  Result := PCardinal(PByte(Bitmap.ScanLine[Y]) + X * 4)^;
end;

procedure TComponentsTest.TestDefaults;
var
  Filter: TCvFilter;
  Detector: TCvQRDetector;
begin
  Filter := TCvFilter.Create(nil);
  Detector := TCvQRDetector.Create(nil);
  try
    Check(Filter.Kind = fkNone);
    CheckEquals(2, Filter.Radius);
    CheckEquals(100, Filter.Amount);
    CheckEquals(128, Filter.Level);
    CheckEquals(50, Filter.LowLevel);
    CheckEquals(10, Filter.Offset);
    CheckEquals(100, Filter.Contrast);
    CheckEquals(100, Filter.Saturation);
    Filter.Radius := 0;
    CheckEquals(1, Filter.Radius);
    Filter.Brightness := 300;
    CheckEquals(255, Filter.Brightness);
    CheckEquals(0, Detector.MaxSize);
    CheckEquals(3, Detector.MarkWidth);
    Check(Detector.MarkColor = clLime);
  finally
    Detector.Free;
    Filter.Free;
  end;
end;

procedure TComponentsTest.TestFilter;
var
  Filter: TCvFilter;
  Source, Target: TBitmap;
begin
  Filter := TCvFilter.Create(nil);
  Source := Plain($FFC04020, afIgnored);
  try
    { It changes nothing by itself. }
    Target := Filter.Apply(Source);
    CheckEquals($FFC04020, Pixel(Target, 5, 5));
    Target.Free;

    Filter.MaxWidth := 10;
    Filter.Grayscale := True;
    Filter.Kind := fkThreshold;
    Filter.Level := 50;
    Filter.Inverted := True;
    Target := Filter.Apply(Source);
    try
      CheckEquals(10, Target.Width);
      CheckEquals(5, Target.Height);
      CheckEquals($FF000000, Pixel(Target, 5, 2));
    finally
      Target.Free;
    end;
    { The source stays. }
    CheckEquals(40, Source.Width);
    CheckEquals($FFC04020, Pixel(Source, 5, 5));
  finally
    Source.Free;
    Filter.Free;
  end;
end;

procedure TComponentsTest.TestEveryFilter;
var
  Filter: TCvFilter;
  Kind: TCvFilterKind;
  Source, Target: TBitmap;
begin
  Filter := TCvFilter.Create(nil);
  Source := Load('korean.pgm');
  try
    { For fkEdges, the lower one is found whatever the names say. }
    Filter.LowLevel := 200;
    for Kind := Succ(Low(TCvFilterKind)) to High(TCvFilterKind) do
    begin
      Filter.Kind := Kind;
      Target := Filter.Apply(Source);
      try
        CheckEquals(300, Target.Width);
        CheckEquals(260, Target.Height);
      finally
        Target.Free;
      end;
    end;
    { Between the black and the gray of the picture, or between the gray and the white }
    Filter.Kind := fkAutoThreshold;
    Filter.Apply(Source).Free;
    CheckTrue((Filter.UsedLevel >= 0) and (Filter.UsedLevel < 255), IntToStr(Filter.UsedLevel));
  finally
    Source.Free;
    Filter.Free;
  end;
end;

procedure TComponentsTest.TestSource;
var
  Filter: TCvFilter;
  Source, Target: TBitmap;
begin
  Filter := TCvFilter.Create(nil);
  Source := Load('korean.pgm');
  try
    Source.Modified := False;
    Target := Filter.Apply(Source);
    Target.Free;
    CheckFalse(Source.Modified);
    Check(Source.PixelFormat = pf24bit);
  finally
    Source.Free;
    Filter.Free;
  end;
end;

procedure TComponentsTest.TestAlpha;
var
  Png: TPngImage;
  Filter: TCvFilter;
  Source, Target: TBitmap;
begin
  Filter := TCvFilter.Create(nil);
  try
    Filter.Inverted := True;
    Source := Plain($80204060, afDefined);
    Target := Filter.Apply(Source);
    Source.Free;
    Check(Target.AlphaFormat = afDefined);
    CheckEquals($80DFBF9F, Pixel(Target, 5, 5));
    Target.Free;

    { Without a meaning, the fourth byte does not make it transparent. }
    Source := Plain($00204060, afIgnored);
    Target := Filter.Apply(Source);
    Source.Free;
    Check(Target.AlphaFormat = afIgnored);
    CheckEquals($FFDFBF9F, Pixel(Target, 5, 5));
    Target.Free;

    Filter.Inverted := False;
    Source := Plain($80402010, afPremultiplied);
    Target := Filter.Apply(Source);
    Source.Free;
    Check(Target.AlphaFormat = afDefined);
    CheckEquals($80804020, Pixel(Target, 5, 5));
    Target.Free;

    { A file keeps its alpha too. }
    Source := Plain($80804020, afDefined);
    Png := TPngImage.Create;
    Png.Assign(Source);
    Source.Free;
    Target := Filter.Apply(Png);
    Png.Free;
    Check(Target.AlphaFormat = afDefined);
    CheckEquals($80804020, Pixel(Target, 5, 5));
    Target.Free;
  finally
    Filter.Free;
  end;
end;

procedure TComponentsTest.TestEmpty;
var
  Filter: TCvFilter;
  Source: TBitmap;
begin
  Filter := TCvFilter.Create(nil);
  Source := TBitmap.Create;
  try
    try
      Filter.Apply(Source).Free;
      Fail('empty');
    except
      on EOpenCV do;
    end;
    try
      Filter.Apply(TGraphic(nil)).Free;
      Fail('nil');
    except
      on EOpenCV do;
    end;
  finally
    Source.Free;
    Filter.Free;
  end;
end;

procedure TComponentsTest.TestDetector;
var
  Detector: TCvQRDetector;
  Source: TBitmap;
  Codes: TArray<TCvCode>;
begin
  Detector := TCvQRDetector.Create(nil);
  Source := Load('korean.pgm');
  try
    CheckEquals('안녕하세요, 아띠 스튜디오', Detector.Read(Source));
    Codes := Detector.Detect(Source);
    CheckEquals(1, Length(Codes));
    CheckEquals(70, Codes[0].Corners[0].X, 3);
    CheckEquals(50, Codes[0].Corners[0].Y, 3);
  finally
    Source.Free;
    Detector.Free;
  end;
  Detector := TCvQRDetector.Create(nil);
  Source := Plain($FFFFFFFF, afIgnored);
  try
    CheckEquals('', Detector.Read(Source));
    CheckEquals(0, Length(Detector.Detect(Source)));
  finally
    Source.Free;
    Detector.Free;
  end;
end;

procedure TComponentsTest.TestSmallerSearch;
var
  Detector: TCvQRDetector;
  Source: TBitmap;
  Image: TCvImage;
  Codes: TArray<TCvCode>;
begin
  Detector := TCvQRDetector.Create(nil);
  Source := Load('korean.pgm');
  Image := ImageOf(Source);
  Source.Free;
  Image.Resize(1200, 1040);
  Source := BitmapOf(Image);
  Image.Free;
  try
    Detector.MaxSize := 400;
    Codes := Detector.Detect(Source);
    CheckEquals(1, Length(Codes));
    CheckEquals('안녕하세요, 아띠 스튜디오', Codes[0].Text);
    { Four times as far as in the small picture }
    CheckEquals(280, Codes[0].Corners[0].X, 12);
    CheckEquals(200, Codes[0].Corners[0].Y, 12);
  finally
    Source.Free;
    Detector.Free;
  end;
end;

procedure TComponentsTest.TestMark;
var
  Detector: TCvQRDetector;
  Source: TBitmap;
begin
  Detector := TCvQRDetector.Create(nil);
  Source := Load('korean.pgm');
  try
    Detector.Mark(Source, Detector.Detect(Source));
    CheckEquals(300, Source.Width);
  finally
    Source.Free;
    Detector.Free;
  end;
end;

{ What a form keeps }
procedure TComponentsTest.TestForm;
var
  Filter, Other: TCvFilter;
  Stream: TMemoryStream;
begin
  Filter := TCvFilter.Create(nil);
  Other := TCvFilter.Create(nil);
  Stream := TMemoryStream.Create;
  try
    Filter.Kind := fkEdges;
    Filter.Level := 90;
    Filter.LowLevel := 95;
    Filter.Inverted := True;
    Stream.WriteComponent(Filter);
    Stream.Position := 0;
    Stream.ReadComponent(Other);
    Check(Other.Kind = fkEdges);
    CheckEquals(90, Other.Level);
    CheckEquals(95, Other.LowLevel);
    CheckTrue(Other.Inverted);
    CheckEquals(2, Other.Radius);
  finally
    Stream.Free;
    Other.Free;
    Filter.Free;
  end;
end;

initialization
  RegisterTest(TComponentsTest.Suite);
end.
