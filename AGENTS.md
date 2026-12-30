# AI 에이전트의 지침

아띠 스튜디오 패키지입니다. 만들고 배포하는 규칙은 아띠 스튜디오 저장소(`SaAkSin/arti-studio`)의 `docs/package-authoring.md`를 따릅니다.

- 고친 뒤에 `ARTI_STUDIO=<아띠 스튜디오의 폴더> tests/run.sh`를 실행합니다. 라이브러리가 없으면 먼저 `scripts/build-opencv.sh linux64`를 실행합니다.
- 유닛을 더하면 `.dpk`의 `contains`에도 적습니다.
- `native/artiocv.h`와 `src/ArtiOpenCV.Lib.pas`는 같은 함수를 선언합니다. 함께 고칩니다.
- C 함수에서 C++ 예외가 나가지 않게 `guarded`나 `run` 안에서 일합니다. 여기서 실수 오류도 막습니다.
- OpenCV의 모듈이나 외부 라이브러리를 더하면 크기와 라이선스를 먼저 확인합니다. 빌드 스크립트가 정해 둔 것과 다르면 멈춥니다.
- FFmpeg을 넣지 않습니다. 영상 파일은 `arti-ffmpeg`이 읽습니다.
- 파스칼에서 `Fail`은 생성자를 오류 없이 끝내는 예약된 이름입니다. 오류를 내는 함수의 이름으로 쓰지 않습니다.
- 소스의 주석은 영어로, 문서와 커밋 메시지는 한국어로 씁니다.
- 릴리스와 버전 태그는 사용자가 정합니다.
