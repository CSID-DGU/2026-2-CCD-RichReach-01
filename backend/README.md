# Backend

Spring Boot 기반 API 서버입니다. 도메인별로 패키지를 나누고, 각 도메인 안에서 기술 계층(controller, service 등)으로 구분합니다.

## 기술 스택

- Java 21, Spring Boot, Gradle
- MySQL, Spring Data JPA, Flyway
- springdoc-openapi (Swagger)

## 패키지 구조

각 도메인(`user`, `card`, `transaction`, `benefit`, `plan`)은 같은 기본 구조를 가집니다.

```
com.richreach
├── global/          공통 (config, entity, exception, response, security)
└── {domain}/
    ├── controller/    REST API (비즈니스 로직 없이 service에 위임)
    ├── service/       비즈니스 로직
    ├── repository/    DB 접근 (Spring Data JPA)
    ├── entity/        JPA Entity
    ├── dto/           요청/응답 DTO (*Request, *Response)
    ├── client/        외부 API 연동 (필요한 도메인만, 예: plan의 LLM 호출)
    └── optimizer/     OR-Tools 최적화 (plan 도메인만)
```

- 다른 도메인의 Entity/Repository는 직접 참조하지 않고 ID 또는 해당 도메인의 service를 통해 호출합니다.
- `optimizer`는 Entity가 아닌 일반 객체를 입출력으로 사용하고, DB 접근은 service가 담당합니다.

## 로컬 실행

### 사전 준비

- Docker Desktop 실행
- JDK 21 (없어도 Gradle이 자동으로 내려받는다)
- 저장소 **루트**에서 `.env` 만들기 (`.env`는 커밋되지 않는다)

```bash
cp .env.example .env          # PowerShell: Copy-Item .env.example .env
```

`.env`의 `MYSQL_PASSWORD`, `MYSQL_ROOT_PASSWORD`를 원하는 값으로 바꾸고, `DATA_ENCRYPTION_KEY`를 채운다.
`DATA_ENCRYPTION_KEY`는 비어 있으면 앱이 시작되지 않는다. 로컬 DB 전용이라 각자 달라도 되고, `openssl rand -base64 32`로 만든다.
`JWT_SECRET`은 비워도 실행된다. (임시 키로 시작하고 경고가 나오며, 앱을 다시 켜면 기존 로그인이 풀린다.)

> ⚠️ **Windows에서는 방법 B(전체를 Docker로 실행)를 쓴다.**
> Windows에서 `./gradlew bootRun`(방법 A, IntelliJ 실행 포함)으로 띄우면 플랜을 생성하는 순간(OR-tools CP-SAT 계산) JVM이 `EXCEPTION_ACCESS_VIOLATION`(`msvcp140.dll`)으로 종료된다.
> JDK에 들어 있는 오래된 `msvcp140.dll`이 OR-tools와 맞지 않아서 생기는 문제로, 앱 코드와는 상관없다. Docker(리눅스)에서는 정상 동작한다.
> 서버가 꺼지면 진행 중이던 플랜 작업은 5분(`plan.generation.timeout`)이 지나야 실패로 처리되어 다시 만들 수 있다.

### 방법 A: DB만 Docker, 앱은 로컬에서 실행 (평소 개발)

```bash
# 저장소 루트에서 DB 실행
docker compose up -d mysql

# backend 폴더에서 .env를 환경변수로 불러온 뒤 앱 실행 (Git Bash, Mac, Linux)
cd backend
set -a; . ../.env; set +a
./gradlew bootRun --args='--spring.profiles.active=local'
```

IntelliJ에서는 Run Configuration의 **Active profiles**에 `local`, **Environment variables**에 `.env` 값(`MYSQL_PASSWORD` 등)을 넣는다.

### 방법 B: 전체를 Docker로 실행

```bash
docker compose up -d --build   # MySQL이 healthy가 된 뒤 backend가 기동된다
```

- 코드를 바꾼 뒤에는 `--build`를 붙여 다시 실행해야 컨테이너에 반영된다.
- 로그 확인: `docker logs -f richreach-backend`
- 확인 전 혜택 규칙까지 써서 플랜을 확인하려면 `.env`에 `BENEFIT_RULE_SELECTION=ALL`을 넣는다.

### 확인

- 헬스체크: http://localhost:8080/actuator/health → `{"status":"UP"}`
- Swagger UI: http://localhost:8080/swagger-ui.html

### 종료

```bash
docker compose down        # 컨테이너 종료 (DB 데이터는 유지)
docker compose down -v     # DB 데이터까지 삭제
```

### 참고

- MySQL 호스트 포트 기본값은 **3307**이다. 로컬에 MySQL이 이미 설치되어 3306을 쓰고 있어도 겹치지 않는다. `.env`의 `DB_PORT`로 바꿀 수 있다.
- 웹 클라이언트를 붙일 때는 `.env`의 `CORS_ALLOWED_ORIGINS`에 허용할 origin을 쉼표로 넣는다. 비워두면 CORS는 닫혀 있다.
- 처음 실행하면 Flyway가 마이그레이션을 자동으로 적용해서 1~3분 걸린다. (카드 데이터 시드가 커서 처음에만 오래 걸린다.) 로컬 DB에서는 Flyway를 켠 기본값으로 실행한다.
- **공용 DB**에 접속해서 실행할 때는 `SPRING_FLYWAY_ENABLED=false`로 실행한다. DB 구조 변경은 DB 담당이 한 번만 적용한다.

### 문제 해결

**MySQL은 `healthy`인데 앱이 `Access denied`로 DB에 접속하지 못할 때**

MySQL의 계정과 비밀번호는 데이터 볼륨(`mysql-data`)을 **처음 만들 때 한 번만** 적용된다. 이후 `.env`의 `MYSQL_USER`, `MYSQL_PASSWORD`, `MYSQL_ROOT_PASSWORD`를 바꿔도 기존 볼륨에는 이전 값이 남아 있어서, MySQL은 정상으로 보이지만(healthcheck는 로그인 없이 서버 실행 여부만 확인한다) 앱의 로그인은 실패한다.

기존 볼륨을 삭제하고 다시 만들면 해결된다.

```bash
docker compose down -v      # 컨테이너와 볼륨 삭제
docker compose up -d mysql  # .env의 새 값으로 다시 생성
```

> ⚠️ `-v`는 **DB 데이터를 모두 삭제**한다. 지워도 되는 개발용 데이터일 때만 실행한다.

## 개발 서버(AWS) 배포

공용 개발 서버는 **EC2(Docker) + RDS MySQL 8.4**로 띄운다. 앱은 `dev` 프로파일([application-dev.yml](src/main/resources/application-dev.yml))로 실행하고, 모든 설정은 환경변수로만 넣는다. 로컬 개발(`local` 프로파일)과 달리 이 프로파일에서는 시연 데이터 생성과 비밀번호 재설정 인증번호 노출이 **아예 꺼져 있고**, 필수 값이 빠지면 앱이 시작되지 않는다.

### 환경변수

| 이름 | 필수 | 설명 |
|---|---|---|
| `DB_HOST` | ✅ | RDS 엔드포인트 (`DB_PORT` 기본 3306, `MYSQL_DATABASE` 기본 `richreach`, `MYSQL_USER` 기본 `richreach`) |
| `MYSQL_PASSWORD` | ✅ | DB 비밀번호 |
| `DATA_ENCRYPTION_KEY` | ✅ | AES-256 키(Base64, 32바이트). `openssl rand -base64 32`. **한 번 정하면 바꾸거나 잃어버리지 않는다.** 바뀌면 저장된 암호화 데이터(CODEF connectedId 등)를 읽을 수 없다. 안전한 곳에 백업한다. |
| `JWT_SECRET` | ✅ | 로그인 토큰 서명 키(32바이트 이상). `openssl rand -base64 48`. 비어 있으면 앱이 시작되지 않는다. 바꾸면 모든 로그인이 풀린다. |
| `CORS_ALLOWED_ORIGINS` | ✅ | 허용할 웹 origin(쉼표로 구분). 모바일 앱만 쓰면 임의의 값을 넣어도 된다. |
| `CODEF_CLIENT_ID`, `CODEF_CLIENT_SECRET`, `CODEF_PUBLIC_KEY` | | 카드사 연동. 비어 있으면 CODEF 호출 때 안내 오류가 난다. |
| `DB_SSL_MODE` | | 기본 `REQUIRED`. RDS 인증서를 검증하려면 `VERIFY_CA` |
| `SWAGGER_ENABLED` | | 기본 `true`. API 문서를 외부에 숨기려면 `false` |
| `BACKEND_BIND` | | 기본 `127.0.0.1`. ALB가 EC2 사설 IP:8080으로 직접 연결할 때만 그 사설 IP를 넣는다. (`0.0.0.0` 금지, 아래 "앞단 구성" 참고) |
| `BENEFIT_RULE_SELECTION` | | 기본 `READY_ONLY`. 시연용으로만 `ALL` |
| `DEMO_PAYMENT_ENABLED` | | 기본 `false`. `true`면 시연용 결제 API(`POST /api/transactions/demo`)가 열려 로그인한 사용자가 자기 카드에 가짜 거래를 만들 수 있다. 시연하는 서버에서만 켠다. 만든 거래는 동기화해도 남는다(승인번호가 `DEMO-`로 시작). |
| `MAIL_USERNAME`, `MAIL_PASSWORD` | | 비밀번호 재설정 인증번호를 보낼 팀 메일 계정과 **앱 비밀번호**. 둘 다 있어야 보낸다. 없으면 인증번호가 전달되지 않는다. 기본 SMTP는 `smtp.gmail.com:587`(STARTTLS)이고 다른 서비스는 `MAIL_HOST`, `MAIL_PORT`를 넣는다. 발송 결과는 로그의 `인증번호 메일` 경고로 확인한다. |
| `OPENAI_API_KEY` | | 월 예산 대화 미리보기. 없으면 해당 기능만 쓸 수 없다. |
| `CODEF_AUTO_SYNC_ENABLED` | | 기본 `false`. `true`면 서버가 매일 새벽(기본 06:00 KST, `CODEF_AUTO_SYNC_CRON`으로 바꿈) 자동 동기화를 켠 사용자의 카드사 계정을 한 명씩 동기화한다. 서버가 사용자를 대신해 카드사를 호출하므로 의도적으로 켤 때만 쓴다. 서버 한 대에서만 켠다. |

값은 서버의 **`.env.dev` 파일 하나**로 넣는다. (커밋되지 않는다) Compose는 AWS Systems Manager Parameter Store를 직접 읽지 않으므로, Parameter Store에 보관한 값을 쓰려면 사람이 서버에서 `.env.dev`로 옮겨 적는다. **저장소, 이미지, 채팅, PR에는 값을 남기지 않는다.**

### 실행

실행 전에 서버의 저장소 루트에 **`.env.dev`를 먼저 만든다.** 없으면 `docker compose`가 파일을 찾지 못해 바로 중단된다. 위 표의 이름과 값을 `이름=값` 한 줄씩 적는다. (`.env.dev`는 `.gitignore`에 있어 커밋되지 않는다)

```bash
# EC2에서 저장소 루트
nano .env.dev                    # 위 환경변수를 입력하고 저장
chmod 600 .env.dev               # 본인만 읽도록 제한
docker compose --env-file .env.dev -f docker-compose.dev.yml up -d --build
docker logs -f richreach-backend
curl -fs http://localhost:8080/actuator/health        # {"status":"UP"}
```

`--env-file .env.dev`는 compose 파일 안의 `${...}` 값(`BACKEND_BIND`)을 읽게 하고, 앱 컨테이너에는 compose의 `env_file`이 같은 파일을 넘긴다.

- 처음 켜면 Flyway가 빈 DB에 V1부터 마이그레이션을 적용해서 1~3분 걸린다. (이미 DB 담당이 구조를 관리하는 공용 DB에 붙일 때는 `SPRING_FLYWAY_ENABLED=false`)
- 코드를 바꾼 뒤에는 `git pull --no-rebase` 후 같은 명령을 다시 실행한다. DB 데이터는 RDS에 있어 컨테이너를 다시 만들어도 유지된다.

### 앞단(HTTPS) 구성: 둘 중 하나를 고른다

앱 컨테이너는 기본으로 **서버 안(`127.0.0.1:8080`)에서만** 받는다. 바깥 요청을 받아 넘기는 앞단을 아래 중 하나로 구성한다.

| 구성 | 방법 | `.env.dev` | 보안 그룹 |
|---|---|---|---|
| **A. 호스트 nginx (기본, 권장)** | EC2에 nginx를 설치해 443(인증서)을 받고 `proxy_pass http://127.0.0.1:8080`으로 넘긴다. | 설정 없음 | 인바운드 80/443만. 8080은 열지 않는다. |
| **B. ALB가 앱으로 직접 연결** | 대상 그룹을 EC2의 **사설 IP:8080**으로 등록한다. 앱을 사설 IP에도 열어야 해서 `BACKEND_BIND=<EC2의 사설 IP>`를 넣는다. | `BACKEND_BIND` | 8080 인바운드를 **ALB의 보안 그룹에서만** 허용한다. |

- ⚠️ `BACKEND_BIND=0.0.0.0`은 쓰지 않는다. Docker가 게시한 포트는 호스트 방화벽(ufw 등) 규칙을 우회하므로, 보안 그룹이 유일한 방어선이 된다.
- 구성 A에서 ALB를 같이 쓰려면 ALB 대상 그룹이 **nginx의 포트**를 향하게 하고, 앱 포트(8080)는 루프백에만 둔다.
- 대상 그룹의 상태 검사 경로는 `/actuator/health`이고(로그인 없이 열린다), 호스트에서 `curl 127.0.0.1:8080`이 되는 것만으로는 ALB가 접근할 수 있는지 알 수 없으니 ALB 쪽 상태가 `healthy`인지 따로 확인한다.

### AWS 카드 상품·혜택 데이터 적재

배포한 DB에는 Flyway가 원본 카탈로그(`card_catalog_raw`, 319종)만 넣습니다. 분석과 혜택 계산에 쓰는 **카드 상품(`card_products`)과 혜택 규칙(`benefit_rules`)은 비어 있어서**, 이 상태로는 보유카드가 카드 상품에 매칭되지 않아 플랜이 비어 나옵니다. 로컬에서 쓰는 카드 12장(혜택 규칙 21개)을 **앱이 시작할 때 한 번 적재하고 승격**합니다. 앱이 EC2에서 RDS로 직접 넣으므로 RDS에 따로 접속할 필요는 없습니다. (적재 방식은 로컬과 같은 `StagingRunner`입니다)

**준비물**: CSV 폴더 하나. 안에 아래 9개 파일이 모두 있어야 합니다. (`csv_8_added_12` 폴더)

| 파일 | 설명 |
|---|---|
| `card_catalog_319.csv`, `source_scopes.csv`, `card_benefits_all.csv`, `card_conditions_all.csv`, `common_standards.csv`, `target_names.csv`, `review_queue.csv`, `special_cases.csv` | 스테이징 CSV 8종. **하나라도 없으면 아무것도 넣지 않고 시작이 중단된다.** |
| `mvp_cards.csv` | 최종 테이블로 승격할 카드(`issuer_code,card_id`). **없으면 승격되는 카드가 0개**다. |
| `card_images.csv` (선택) | 카드 이미지 주소. 있으면 승격이 끝난 뒤 `card_products.image_url`을 채운다. 없으면 이미지는 `null`이다. (아래 "카드 이미지" 참고) |

> `Downloads\319종_카드혜택_전체자료` 폴더에는 `mvp_cards.csv`가 없어서 그 폴더만으로는 승격이 안 됩니다. 로컬에서 쓰는 12장 폴더를 사용하세요.
> CSV는 `.gitignore`(`*.csv`)로 저장소에 올라가지 않습니다. 서버로 직접 복사합니다.

**절차**

내 PC와 서버(EC2)를 번갈아 씁니다. **명령을 어느 창에서 치는지** 구분하세요.

| 표시 | 창 | 프롬프트 모양 |
|---|---|---|
| 🖥️ 내 PC | PowerShell 또는 Git Bash | `PS C:\...>` 또는 `...MINGW64...$` |
| ☁️ 서버 | SSH로 접속한 창 | `ubuntu@ip-...:~$` |

```bash
# 1) ☁️ 서버: CSV를 받을 폴더를 만들고 소유자를 본인으로 바꾼다. (앱을 시작하기 전에)
sudo mkdir -p /opt/richreach-data/staging
sudo chown "$USER":"$USER" /opt/richreach-data/staging
ls -ld /opt/richreach-data/staging             # 소유자가 ubuntu(본인)여야 한다

# 2) 🖥️ 내 PC: CSV 폴더를 서버 홈으로 복사한다. (서버 창이 아니라 내 PC 창에서 친다)
scp -i "<키 파일 경로>" -r "<csv_8_added_12 폴더>" ubuntu@<EC2 주소>:~/

# 3) ☁️ 서버: 받은 CSV를 적재 폴더로 옮기고 읽기 권한을 준다.
cp ~/csv_8_added_12/*.csv /opt/richreach-data/staging/
chmod -R a+rX /opt/richreach-data/staging      # 컨테이너의 앱 사용자가 읽을 수 있게 한다
ls -l /opt/richreach-data/staging               # CSV 9개가 보여야 한다

# 4) ☁️ 서버: 저장소 루트(docker-compose.dev.yml과 .env.dev가 있는 폴더)로 이동해서 .env.dev에 두 줄을 추가한다.
#    (값에는 컨테이너 안 경로를 쓴다) SSH로 접속하면 홈 폴더에서 시작하므로 먼저 이동해야 한다.
cd ~/richreach                                  # 예: 소스를 ~/richreach에 풀었다면. 다른 폴더에 풀었다면 그 폴더로 이동
ls -a                                           # docker-compose.dev.yml 과 .env.dev 가 보여야 한다
#    편집 (nano .env.dev) 후 아래 두 줄을 추가한다.
#      STAGING_LOAD_ON_STARTUP=true
#      STAGING_CSV_DIR=/data/staging
#    시연용으로 혜택까지 보려면 BENEFIT_RULE_SELECTION=ALL 도 넣는다. (아래 참고)

# 5) ☁️ 서버: 4)번과 같은 폴더에서 앱을 다시 시작해 한 번 적재한다. (코드를 바꾸지 않았으면 --build는 필요 없다)
#    --env-file과 -f의 상대 경로는 명령을 실행한 폴더 기준이라, 다른 폴더에서 치면 파일을 찾지 못한다.
docker compose --env-file .env.dev -f docker-compose.dev.yml up -d

# 6) ☁️ 서버: 로그에서 결과를 확인한다.
docker logs richreach-backend 2>&1 | grep -E "staging|promotion"
```

- **1)번을 건너뛰면** 앱을 시작할 때 Docker가 이 폴더를 `root` 소유로 만들어서, 3)번의 복사가 `Permission denied`로 실패하고 `chmod`도 `Operation not permitted`가 됩니다. 그때도 1)번의 `sudo chown`으로 해결합니다.
- **2)번은 내 PC 창에서** 칩니다. 서버 창에서 치면 `Identity file ... not accessible`이 나옵니다. (서버에는 내 PC의 키 파일이 없습니다) Git Bash에서는 경로에 `\` 대신 `/`를 쓰세요. (`C:/Users/...`) 경로에 공백이나 한글이 있으면 큰따옴표로 감쌉니다.
- `scp`로 `/opt/...`에 바로 보내지 말고 **홈(`~/`)으로 보낸 뒤 3)번처럼 옮기세요.** `/opt` 아래는 권한이 달라 복사가 막힙니다.
- 4)번에서 `.env.dev`는 `KEY=값` 모양으로 **`=` 양옆에 공백 없이**, 같은 키를 **두 번 쓰지 않습니다.** (`KEY = 값`처럼 공백이 있으면 앱이 값을 못 읽을 수 있습니다) 편집한 뒤에는 `sed 's/=.*/=(값 숨김)/' .env.dev`로 키 이름만 확인하면 값이 노출되지 않습니다.

로그에 아래처럼 나오면 성공입니다.

```
[staging] MVP 카드 12개 표시, ...
[promotion] MVP 카드 12개 -> card_products 12, benefit_rules 21, performance_tiers 21, ...
```

**카드 이미지 (#308)**: 팀에서 모은 "331종 카드 이미지 URL" CSV를 **`card_images.csv`라는 이름으로** 같은 폴더(`/opt/richreach-data/staging`)에 함께 복사하면, 위 5)번에서 승격이 끝난 뒤 자동으로 반영됩니다. (파일 이름이 다르면 읽지 않습니다) 서버에서 3)번을 할 때 아래처럼 이름을 바꿔 복사하세요.

```bash
# 🖥️ 내 PC: 이미지 CSV를 서버 홈으로 복사한다. (2번과 같은 방식)
scp -i "<키 파일 경로>" "<331종_카드_이미지_URL.csv 경로>" ubuntu@<EC2 주소>:~/

# ☁️ 서버: 이름을 card_images.csv로 바꿔 적재 폴더에 둔다.
cp ~/331종_카드_이미지_URL.csv /opt/richreach-data/staging/card_images.csv
chmod a+r /opt/richreach-data/staging/card_images.csv
```

- 쓰는 행은 `image_type=CARD_FRONT`, `url_status=VERIFIED_IMAGE`이고 주소가 `https://`로 시작하는 행뿐입니다. 제3자 게시물 이미지(`THIRD_PARTY_CARD_FRONT`, 우리 K-패스 쿠키 체크 `839035` 등)는 사용 권리를 확인하지 못해서 **넣지 않고 `null`로 둡니다.** 앱은 `imageUrl`이 `null`이면 기본 이미지를 보여줘야 합니다.
- 카드 상품에 없는 카드(승격하지 않은 카드)는 건너뜁니다. 12장만 승격했으면 331행 중 최대 11장에 이미지가 들어갑니다. 나중에 카드를 더 승격한 뒤 다시 적재하면 채워집니다. 여러 번 적재해도 결과가 같고, 파일에 없는 카드의 기존 이미지는 지우지 않습니다.
- 이미지 파일이 아니라 **카드사 서버의 주소만** 저장합니다. 카드사가 주소를 바꾸면 이미지가 깨질 수 있고, 외부 서비스에 공개하기 전에 이미지 사용 권리를 확인해야 합니다.
- 로그: `[card-images] 카드 이미지 반영 11개, 카드 상품에 없어 건너뜀 319개, 쓰지 않은 행 1개`

- `MVP로 선택된 카드가 없어 옮긴 것이 없습니다` 경고: `mvp_cards.csv`가 없거나 내용이 비었다.
- `CSV 파일이 없습니다: ...`로 시작이 중단: 서버의 `/opt/richreach-data/staging`가 **비어 있거나** 파일 이름이 틀렸다. `ls -l /opt/richreach-data/staging`로 호스트 폴더를, `docker exec richreach-backend ls /data/staging`으로 컨테이너 안을 확인한다. 이 오류가 나는 동안에는 컨테이너가 **다시 시작을 반복**하고(`restart: unless-stopped`) 같은 오류가 로그에 계속 쌓인다. CSV를 채운 뒤 `docker compose --env-file .env.dev -f docker-compose.dev.yml restart`로 다시 시작한다. (설정은 바꾸지 않고 파일만 채운 경우이고, `.env.dev`를 바꿨다면 `restart`가 아니라 `up -d`를 쓴다)
- `STAGING_CSV_DIR가 비어 있습니다`: `.env.dev`에 `STAGING_CSV_DIR=/data/staging`이 없다.
- 로그에 `WARN`으로 `같은 키가 N건 겹칩니다`, `알려진 누락`, `catalog_without_raw` 같은 줄이 나오는 것은 원본 자료의 알려진 특성이라 정상이다. (`[staging-check]`가 `OK`가 아닌 줄이 `WARN`이어도 적재는 진행된다)

**끝난 뒤 반드시 끕니다.** `.env.dev`에서 `STAGING_LOAD_ON_STARTUP`을 지우거나 `false`로 바꾼 뒤, **컨테이너를 다시 만들어 적용합니다.** (켜 둬도 같은 행을 갱신(upsert)해서 중복은 생기지 않지만, 시작할 때마다 시간이 들고 CSV가 없으면 앱이 시작에 실패합니다)

```bash
docker compose --env-file .env.dev -f docker-compose.dev.yml up -d     # 설정(.env.dev)이 바뀌었으면 컨테이너를 다시 만든다
```

- `docker compose restart`는 **`.env.dev`를 다시 읽지 않아서**, 설정을 끈 뒤 `restart`만 하면 컨테이너에 `STAGING_LOAD_ON_STARTUP=true`가 그대로 남아 매번 다시 적재합니다. **`.env.dev`를 바꿨을 때는 `up -d`, 파일만 채우고 설정은 그대로일 때는 `restart`** 를 씁니다.
- 적용됐는지는 로그에 `[staging]`, `[promotion]` 줄이 더 이상 나오지 않는 것으로 확인합니다: `docker logs --tail 30 richreach-backend 2>&1 | grep -E "staging|promotion|Started"`

서버 홈에 받아 둔 임시 복사본도 지웁니다: `sudo rm -rf ~/csv_8_added_12`

**DB에서 확인 (선택)**: EC2에서 `mysql -h <RDS 엔드포인트> -u <사용자> -p --ssl-mode=REQUIRED <DB 이름>`으로 접속해 확인합니다. 비밀번호는 입력창에 직접 칩니다.

```sql
select count(*) from card_products;          -- 12
select count(*) from benefit_rules;           -- 21
select count(*) from performance_tiers;       -- 21
select issuer_code, card_id, recommendable from card_products order by 1, 2;
```

**알아둘 점**
- 승격된 12장 중 **혜택 규칙이 있는 카드는 6장**(BC 2, 카카오뱅크 1, KB 노리 체크 1, 우리 K-패스 1)입니다. 신한 6장과 하나 1장은 규칙이 0개입니다.
- `recommendable`이 모두 0인 것은 `card_status`가 미확정(비어 있음)이거나 발급 중단·선불카드여서 신규 추천 후보에서 빠지는 것이고, 보유카드 분석에는 영향이 없습니다.
- 사람이 원문과 대조해 확인한 혜택 규칙(`rule_engine_ready`)이 0개면, 서버 기본값(`BENEFIT_RULE_SELECTION=READY_ONLY`)에서는 금전 혜택을 계산하지 못합니다. `ALL`은 검증 전 규칙의 참고용 실험에만 사용하며 실제 추천 화면에는 연결하지 않습니다.
- 이 12장이 아닌 카드(예: IBK 발급 BC카드)는 카드 상품에 매칭되지 않아 분석과 재계산에서 빠집니다.

### 이미 적재된 스테이징 카드 승격 (CSV 8종 재적재 없음)

공용 DB에 `stg_card_catalog`는 있지만 필요한 카드가 `card_products`에 빠져 있을 때 사용합니다. 운영 상품이 일부 있는 경우에도 같은 원본 키는 갱신하고 누락된 상품은 추가합니다. 기존 스테이징 혜택을 다시 적재하지 않으므로 DB에만 추가된 행을 오래된 CSV로 덮어쓰지 않습니다. 카드 331종을 모두 승격하려면 **현재 DB의 카드 키와 대조한** `issuer_code,card_id` 형식의 `mvp_cards.csv`를 준비합니다. 331종보다 적게 승격할 때는 해당 카드만 적고 예상 카드 수도 동일하게 지정합니다. 이 작업은 카드 상품과 보류 중 혜택 행을 운영 테이블로 복사하지만, `rule_engine_ready`를 승인하지는 않습니다.

```sql
-- 실행 전, 공용 DB에서 읽기 전용으로 확인
select count(*) from stg_card_catalog;
select count(*) from stg_card_benefit;
select count(*) from stg_card_catalog where mvp_selected = 'SELECTED';
select count(*) from card_products;
select count(*) from benefit_rules where rule_engine_ready = 1;
```

서버의 `/opt/richreach-data/staging/mvp_cards.csv`에 목록을 놓고 `.env.dev`에 다음 값을 **한 번만** 설정합니다. 기존 `STAGING_LOAD_ON_STARTUP`은 `false`여야 합니다. `card_images.csv`가 같은 폴더에 있으면 공식 이미지 주소도 함께 반영합니다.

```dotenv
STAGING_LOAD_ON_STARTUP=false
STAGING_PROMOTE_EXISTING_ON_STARTUP=true
STAGING_PROMOTION_MANIFEST=/data/staging/mvp_cards.csv
STAGING_PROMOTION_EXPECTED_CARDS=331
BENEFIT_RULE_SELECTION=READY_ONLY
```

`docker compose --env-file .env.dev -f docker-compose.dev.yml up -d --build`로 새 이미지를 배포하고 `docker logs richreach-backend`에서 `[promotion-existing]` 건수를 확인합니다. 목록의 카드 수가 다르거나 DB에 없는 카드가 하나라도 있으면 **선택과 승격을 모두 취소**합니다. 성공하면 `STAGING_PROMOTE_EXISTING_ON_STARTUP=false`로 되돌리고 `docker compose --env-file .env.dev -f docker-compose.dev.yml up -d`로 컨테이너를 다시 만듭니다. `.env.dev` 변경 후 단순 `restart`는 새 값을 적용하지 않습니다.

```sql
-- 실행 후: 카드·혜택의 복사와 계산 승인 상태를 각각 확인
select count(*) from card_products;
select count(*) from benefit_rules;
select count(*) from benefit_rules where rule_engine_ready = 1;
```

마지막 수가 0이면 DB의 0건 승격 문제는 풀렸어도 금전 추천은 아직 준비되지 않은 상태입니다. 카드사 공식 원문과 계산 조건을 대조해 승인 가능한 혜택만 별도 처리해야 합니다.

### 보안 설정 체크리스트

- RDS 보안 그룹은 **EC2의 보안 그룹에서 오는 3306만** 허용한다. (퍼블릭 액세스 끔)
- EC2 보안 그룹은 80/443(앞단)과 관리용 22(내 IP만)만 연다. 8080은 열지 않는다. (구성 B는 ALB 보안 그룹에서만)
- RDS 자동 백업을 켜고, `DATA_ENCRYPTION_KEY`는 DB 백업과 따로 보관한다.
- 시연 데이터(`DEMO_SEED_*`)는 `dev`에서 동작하지 않고, 공용 DB에는 어떤 경우에도 만들지 않는다.

## 테스트

```bash
./gradlew test
```

CI: [backend-ci.yml](../.github/workflows/backend-ci.yml)

## 월 예산 챗봇 미리보기

로그인한 사용자는 `POST /api/plans/chat/preview`로 현재 월 예산 초안과 메시지를 보낸다. 서버는 OpenAI에서 대화 답변과 업종별 예산·계획 방향 수정 의도를 받아, 기존 예산 규칙으로 검증한 **수정안**을 반환한다. 이 API는 플랜을 저장하거나 카드 혜택을 계산하지 않는다. 화면 연결과 확인 절차는 [월 예산 챗봇 API 문서](../docs/api/plan-chat.md)를 참고한다.

서버 실행 환경에 `OPENAI_API_KEY`를 설정한다. `OPENAI_MODEL`의 기본값은 `gpt-5-nano`다. 키는 프론트엔드 코드나 Git에 넣지 않는다. 키가 없어도 서버는 시작되며, 이 엔드포인트를 호출하면 `PLAN-007`을 반환한다.
