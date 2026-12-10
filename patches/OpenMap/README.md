# OpenMap 0.8.17 포에버

[CurseForge 원본 파일 10052842](https://www.curseforge.com/wow/addons/openmap/files/10052842)의 SHA-256은 475a4fd1e8409d91e769068452ed0053d74726df003b23534c064250e5afafee이다.

원본 ZIP을 풀고 OpenMap 폴더에서 다음 명령을 실행한다.

    git -c core.autocrlf=false apply --whitespace=nowarn <경로>/v0.8.17-ko.patch

기존 한글화와 분할 로딩, 타일 캐시, 일반 월드맵 핀의 전투 보호를 유지한다. 변경 파일은 설치본과 해시를 대조했다.

# OpenMap 0.8.14 포에버

[CurseForge 원본 파일 9852438](https://www.curseforge.com/wow/addons/openmap/files/9852438)의 SHA-256은 `5195d3ca704622468d448aad883a4cf97b9005e801983674a3ea8d237f854106`이다.

원본 ZIP을 풀고 `OpenMap` 폴더 안에서 `git -c core.autocrlf=false apply --whitespace=nowarn <경로>/v0.8.14-ko.patch`를 실행한다.
기존 한글화, 지도 그림 생성 생략, 타일 캐시와 분할 로딩을 유지한다. 새 타일이 준비될 때까지 이전 그림을 유지하는 v0.8.14 동작과 전장 지도 처리도 포함한다.

[v0.8.13 패치](v0.8.13-ko.patch)는 [해당 버전의 원본 파일 9753379](https://www.curseforge.com/wow/addons/openmap/files/9753379)에 적용한다. 원본 SHA-256은 `f961de77569ea40f3cd523835b538f95c72582baf4459d34ede4af3a13097a58`이다.
