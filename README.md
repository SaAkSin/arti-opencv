# 아띠 OpenCV
> 그림에 필터를 적용하고 QR 코드를 찾아 읽는 아띠 스튜디오 컴포넌트

[OpenCV](https://opencv.org) 5.1을 씁니다. 찾는 말: 이미지 필터, 흐림, 블러, 윤곽선, 이진화, 선명하게, 크기 변환, 흑백, 밝기, 대비, QR 코드, 큐알, 컴퓨터 비전, image filter, blur, edge detection, threshold, resize, QR code reader, computer vision, `TCvFilter`, `TCvQRDetector`, `TCvImage`.

## 설치

프로젝트 폴더에서 `arti add saaksin/arti-opencv`를 실행합니다. 저장소를 직접 받았다면 아띠 스튜디오의 **Component > Install Packages...**에서 **Add File...**을 누르고 `packages/ArtiOpenCVComponents.dpk`를 고릅니다.

OpenCV는 따로 설치하지 않습니다. 아띠 스튜디오 0.2.2 이상에서 이 컴포넌트를 쓰는 프로그램을 빌드하면 라이브러리가 함께 들어갑니다. IDE 밖에서 컴파일했으면 `arti bundle <프로그램>`을 실행합니다. 받는 크기는 3~9MB, 앱에서 차지하는 크기는 Mac에서 6~12MB, 리눅스와 윈도우즈에서 18~22MB입니다.

## 사용 예

팔레트의 **Vision** 쪽에서 `TCvFilter`와 `TCvQRDetector`를 폼에 놓습니다.

```pascal
procedure TForm1.EdgesButtonClick(Sender: TObject);
var
  Picture: TBitmap;
begin
  CvFilter1.Kind := fkEdges;
  Picture := CvFilter1.Apply(Image1.Picture.Graphic);
  try
    Image2.Picture.Assign(Picture);
  finally
    Picture.Free;
  end;
end;

procedure TForm1.ReadButtonClick(Sender: TObject);
begin
  Edit1.Text := CvQRDetector1.Read(Image1.Picture.Graphic);
end;
```

## TCvFilter

`Apply(Source)`는 비트맵, PNG, JPEG 같은 그림을 받아 새 `TBitmap`을 만듭니다. 받은 쪽이 `Free`하고, 원본은 바뀌지 않습니다. 크기를 줄이고, 흑백과 색을 바꾼 다음 `Kind`의 필터를 적용합니다.

| `Kind` | 하는 일 | 쓰는 속성 |
| --- | --- | --- |
| `fkNone` | 크기와 색만 바꿉니다 | |
| `fkBlur`, `fkGaussianBlur` | 흐리게 | `Radius` |
| `fkMedianBlur` | 점 모양의 잡티를 없앱니다 | `Radius`(127까지) |
| `fkSmooth` | 경계는 두고 면만 매끄럽게. 반지름이 크면 느립니다 | `Radius`(50까지) |
| `fkSharpen` | 선명하게 | `Radius`, `Amount`(%) |
| `fkEdges` | 검은 바탕에 흰 윤곽선 | `Level`, `LowLevel` |
| `fkThreshold` | `Level`보다 밝으면 흰색, 아니면 검은색 | `Level` |
| `fkAutoThreshold` | 기준을 스스로 찾습니다. 찾은 값은 `UsedLevel` | |
| `fkAdaptiveThreshold` | 주위와 비교합니다. 조명이 고르지 않은 문서에 알맞습니다 | `Radius`, `Offset` |
| `fkErode`, `fkDilate` | 어두운 부분이나 밝은 부분을 넓힙니다 | `Radius` |
| `fkOpen`, `fkClose` | 작은 밝은 점이나 어두운 점을 없앱니다 | `Radius` |
| `fkEqualize` | 어두운 곳과 밝은 곳의 대비를 살립니다 | |

| 속성 | 뜻 |
| --- | --- |
| `Radius` | 픽셀마다 둘레를 얼마나 볼지. 1이면 3×3 |
| `MaxWidth`, `MaxHeight` | 이 크기에 맞게 줄입니다. 비율은 그대로이고 키우지 않습니다. 0이면 제한이 없습니다 |
| `Grayscale`, `Inverted` | 흑백으로, 마지막에 색을 뒤집기 |
| `Brightness` | -255에서 255. 0이면 그대로 |
| `Contrast`, `Saturation` | %. 100이면 그대로 |

투명한 부분은 유지되고, 흐리게 하거나 줄일 때 투명한 픽셀의 색이 섞이지 않습니다.

## TCvQRDetector

| 속성, 메서드 | 뜻 |
| --- | --- |
| `Read(Source)` | 처음 읽은 코드의 글. 없으면 빈 글 |
| `Detect(Source)` | 모든 코드(`TCvCode`): `Text`, `Data`(바이트), `Corners`(네 꼭짓점), `Bounds`, `IsRead`. 찾았지만 읽지 못한 코드는 `IsRead`가 `False`입니다 |
| `Mark(Bitmap, Codes)` | 찾은 코드에 테두리를 그립니다. `MarkColor`, `MarkWidth` |
| `MaxSize` | 큰 그림을 이 크기로 줄여 빨리 찾습니다. 작은 코드는 놓칠 수 있습니다. 0이면 줄이지 않습니다 |

## 코드에서 여러 단계로 쓰기

유닛 `ArtiOpenCV.Images`의 `TCvImage`는 VCL을 쓰지 않아 서버 프로그램에서도 됩니다. 필터를 차례로 적용하고, 돌리기, 뒤집기, 자르기, 크기 바꾸기도 있습니다. 폼에서는 `ArtiOpenCV.Components`의 `ImageOf`와 `BitmapOf`로 `TBitmap`과 바꿉니다.

```pascal
Image := ImageOf(Image1.Picture.Graphic);
try
  Image.Fit(1600, 1600);
  Image.Blur(cbMedian, 1);
  Image.AdaptiveThreshold(12, 10);
  Result := BitmapOf(Image);
finally
  Image.Free;
end;
```

그림 하나는 한 번에 한 스레드에서만 씁니다. 서로 다른 그림은 여러 스레드에서 함께 처리해도 됩니다. 잘못된 값이나 빈 그림은 `EOpenCV`가 됩니다.

## 플랫폼

macOS 11 이상(Apple Silicon과 Intel), 윈도우즈 10 이상 x86-64, 리눅스 x86-64(glibc 2.28 이상)입니다. `TCvImage`는 네 플랫폼에서 자동으로 시험합니다. 컴포넌트와 화면은 리눅스에서만 시험했습니다.

## 아직 안 되는 것

- 카메라 영상과 얼굴 검출은 다음 단계에서 다룹니다.
- 영상 파일은 [arti-ffmpeg](https://github.com/SaAkSin/arti-ffmpeg)으로 읽습니다. 이 라이브러리에는 영상과 그림 파일을 읽는 기능이 없고, 그림 파일은 VCL이 읽습니다.
- 바코드(EAN, Code 128 등)는 읽지 않습니다. QR 코드를 만드는 기능도 없습니다.
- UTF-8이 아닌 글: 일본어 한자 방식의 QR 코드는 `Data`에 Shift JIS 바이트가 들어오고 `Text`는 비어 있습니다. EUC-KR로 만든 옛 QR 코드의 한글은 깨져 보입니다.

## 라이브러리

OpenCV는 C++이라 파스칼에서 바로 부를 수 없습니다. `native`의 작은 C 함수 뒤에 필요한 모듈(`core`, `imgproc`, `objdetect`와 이들이 쓰는 모듈)만 합쳐 파일 하나(`artiopencv`)로 만들었습니다. 프로그램에 링크하지 않고 처음 쓸 때 엽니다. 라이브러리가 없어도 프로그램은 시작되고, 쓸 때 `EOpenCV`가 납니다. 직접 빌드한 것을 쓰려면 환경 변수 `ARTI_OPENCV`에 폴더를 적습니다.

### 새로 만들기

1. `native`를 고치거나 `scripts/build-opencv.sh`의 OpenCV 태그와 커밋을 고칩니다. 전의 유닛과 맞지 않게 바꾸면 `ARTIOCV_INTERFACE`와 `ArtiOpenCV.Lib`의 `NeededInterface`를 함께 올립니다.
2. `scripts/publish-opencv.sh`의 `RELEASE`를 새 이름으로 바꿉니다.
3. `main`에 올리면 GitHub Actions의 **Libraries**가 네 플랫폼에서 빌드하고 시험한 뒤 릴리스를 만듭니다.
4. 작업의 요약에 나온 해시와 릴리스의 주소를 `arti.json`의 `libraries`에 적습니다.
5. 패키지의 새 버전 태그를 올립니다.

## 시험

```sh
scripts/build-opencv.sh linux64    # 처음 한 번. 코어 네 개에서 6분쯤 걸립니다
ARTI_STUDIO=../arti-studio tests/run.sh
```

`tests/run-images.sh`는 Free Pascal만 있으면 되고, 컴포넌트와 팔레트의 시험은 뺍니다.

## 라이선스

이 패키지는 [MIT](LICENSE), OpenCV는 [Apache 2.0](https://github.com/opencv/opencv/blob/5.1.0/LICENSE)입니다. 소스가 공개되지 않은 앱에도 넣을 수 있습니다. 앱을 배포할 때 함께 들어간 `licenses` 폴더(Mac의 앱은 `Contents/Resources/Licenses`)를 빼지 않으면 됩니다. OpenCV에 들어 있는 다른 코드의 라이선스도 그 안의 `THIRD-PARTY.txt`에 모았습니다. GPL인 부분과 OpenCV가 자유롭지 않다고 분류한 알고리즘(nonfree)은 넣지 않았습니다.
