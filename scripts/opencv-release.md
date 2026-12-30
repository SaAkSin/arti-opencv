arti-opencv가 앱에 함께 넣는 OpenCV 5.1의 라이브러리입니다. 패키지의 버전이 아니라 라이브러리 파일을 보관하는 릴리스입니다. 아띠 스튜디오와 `arti`가 필요한 파일을 자동으로 받으므로 직접 내려받지 않아도 됩니다.

| 파일 | 플랫폼 | 필요한 것 |
| --- | --- | --- |
| `macos-arm64.tar.gz` | macOS Apple Silicon | macOS 11.0 이상 |
| `macos-x64.tar.gz` | macOS Intel | macOS 11.0 이상 |
| `linux64.tar.gz` | 리눅스 x86-64 | glibc 2.28 이상 |
| `win64.tar.gz` | 윈도우즈 x86-64 | 윈도우즈 10 이상 |

- **내용:** OpenCV의 `core`, `imgproc`, `objdetect`와 이들에 필요한 모듈을, 파스칼에서 부를 수 있는 C 함수 뒤에 합친 파일 하나입니다. 영상 파일, 카메라, 신경망(`dnn`)은 들어 있지 않습니다.
- **라이선스:** OpenCV는 OpenCV 프로젝트의 소프트웨어이고 Apache 2.0입니다. 함께 들어간 다른 코드의 라이선스는 압축 파일의 `THIRD-PARTY.txt`에 있습니다. GPL인 부분은 없습니다.
- **소스:** 고치지 않은 OpenCV의 태그 `5.1.0`과 이 저장소의 `native`입니다. `scripts/build-opencv.sh`로 만들었습니다.
- **주의:** `arti.json`이 이 릴리스의 주소와 해시를 가리킵니다. 파일을 바꾸거나 지우지 마세요.

`arti.json`에 적을 해시:
