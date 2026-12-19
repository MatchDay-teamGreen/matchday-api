-- =====================================================================
-- matchday 초기 스키마 (MySQL 8.0, InnoDB, utf8mb4)
-- 설계 문서: ERD & REST API 설계 (Claude Doc)
--
-- 규칙
--  - 상태값은 VARCHAR + JPA @Enumerated(EnumType.STRING)
--  - 실력 등급은 1~4 TINYINT (하하=1, 하=2, 중=3, 상=4) + AttributeConverter
--  - 시각 컬럼은 DATETIME(6) (JPA LocalDateTime 마이크로초 정밀도와 맞춤)
--  - MATCH는 MySQL 예약어라 경기 테이블 이름은 matches
-- =====================================================================

-- ---------------------------------------------------------------------
-- 회원·팀 도메인
-- ---------------------------------------------------------------------

CREATE TABLE member (
    id          BIGINT       NOT NULL AUTO_INCREMENT,
    email       VARCHAR(100) NOT NULL,
    password    VARCHAR(100) NOT NULL COMMENT 'BCrypt 해시',
    nickname    VARCHAR(30)  NOT NULL,
    phone       VARCHAR(20)  NOT NULL,
    role        VARCHAR(20)  NOT NULL COMMENT 'USER, ADMIN',
    status      VARCHAR(20)  NOT NULL COMMENT 'ACTIVE, SUSPENDED',
    created_at  DATETIME(6)  NOT NULL,
    updated_at  DATETIME(6)  NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uk_member_email (email),
    UNIQUE KEY uk_member_nickname (nickname)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE region (
    code          CHAR(5)     NOT NULL COMMENT '행정표준 시·군·구 코드 앞 5자리',
    sido_code     CHAR(2)     NOT NULL,
    sido_name     VARCHAR(20) NOT NULL,
    sigungu_name  VARCHAR(20) NOT NULL,
    created_at    DATETIME(6) NOT NULL,
    updated_at    DATETIME(6) NOT NULL,
    PRIMARY KEY (code),
    KEY idx_region_sido (sido_code)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE team (
    id                 BIGINT        NOT NULL AUTO_INCREMENT,
    name               VARCHAR(30)   NOT NULL,
    team_type          VARCHAR(20)   NOT NULL COMMENT 'AMATEUR, DISTRICT(구청 등록)',
    district_office    VARCHAR(30)   NULL     COMMENT '구청 등록 팀만',
    region_code        CHAR(5)       NOT NULL,
    active_schedule    VARCHAR(50)   NULL     COMMENT '주 활동 요일·시간',
    intro              VARCHAR(300)  NULL,
    self_skill_level   TINYINT       NOT NULL COMMENT '자기신고 등급 1~4',
    rated_skill_avg    DECIMAL(3, 2) NULL     COMMENT '최근 10경기 평균, 3경기 미만이면 NULL',
    rated_match_count  INT           NOT NULL DEFAULT 0,
    manner_score       DECIMAL(3, 2) NOT NULL DEFAULT 5.00,
    no_show_count      INT           NOT NULL DEFAULT 0,
    status             VARCHAR(20)   NOT NULL COMMENT 'PENDING, VERIFIED, REJECTED',
    verified_at        DATETIME(6)   NULL,
    created_at         DATETIME(6)   NOT NULL,
    updated_at         DATETIME(6)   NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uk_team_name (name),
    KEY idx_team_region (region_code),
    CONSTRAINT fk_team_region FOREIGN KEY (region_code) REFERENCES region (code),
    CONSTRAINT ck_team_self_skill CHECK (self_skill_level BETWEEN 1 AND 4),
    CONSTRAINT ck_team_rated_skill CHECK (rated_skill_avg IS NULL OR rated_skill_avg BETWEEN 1 AND 4),
    CONSTRAINT ck_team_district CHECK (team_type <> 'DISTRICT' OR district_office IS NOT NULL)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE team_member (
    id          BIGINT      NOT NULL AUTO_INCREMENT,
    team_id     BIGINT      NOT NULL,
    member_id   BIGINT      NOT NULL,
    role        VARCHAR(20) NOT NULL COMMENT 'CAPTAIN, MANAGER, MEMBER',
    created_at  DATETIME(6) NOT NULL,
    updated_at  DATETIME(6) NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uk_team_member (team_id, member_id),
    KEY idx_team_member_member (member_id),
    CONSTRAINT fk_team_member_team FOREIGN KEY (team_id) REFERENCES team (id),
    CONSTRAINT fk_team_member_member FOREIGN KEY (member_id) REFERENCES member (id)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

-- 증빙 이미지. sha256 UNIQUE로 같은 캡처 재사용을 DB가 막는다.
CREATE TABLE uploaded_file (
    id            BIGINT       NOT NULL AUTO_INCREMENT,
    uploader_id   BIGINT       NOT NULL,
    s3_key        VARCHAR(200) NOT NULL,
    sha256        CHAR(64)     NOT NULL,
    purpose       VARCHAR(20)  NOT NULL COMMENT 'TEAM_PROOF, BOOKING_PROOF',
    content_type  VARCHAR(50)  NOT NULL,
    size_bytes    INT          NOT NULL,
    created_at    DATETIME(6)  NOT NULL,
    updated_at    DATETIME(6)  NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uk_uploaded_file_sha256 (sha256),
    KEY idx_uploaded_file_uploader (uploader_id),
    CONSTRAINT fk_uploaded_file_uploader FOREIGN KEY (uploader_id) REFERENCES member (id)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

-- 팀 인증 신청 이력. 현재 상태는 team.status, 이력은 여기.
CREATE TABLE team_verification (
    id               BIGINT       NOT NULL AUTO_INCREMENT,
    team_id          BIGINT       NOT NULL,
    requested_type   VARCHAR(20)  NOT NULL COMMENT 'AMATEUR, DISTRICT',
    district_office  VARCHAR(30)  NULL,
    proof_file_id    BIGINT       NULL     COMMENT '구청 등록 팀만 필수',
    status           VARCHAR(20)  NOT NULL COMMENT 'PENDING, APPROVED, REJECTED',
    reject_reason    VARCHAR(200) NULL,
    reviewed_by      BIGINT       NULL,
    reviewed_at      DATETIME(6)  NULL,
    created_at       DATETIME(6)  NOT NULL,
    updated_at       DATETIME(6)  NOT NULL,
    -- MySQL엔 부분 유니크 인덱스가 없어서 생성 컬럼으로 "팀당 대기 중 신청 1건"을 보장한다.
    -- PENDING이 아니면 NULL이 되고, NULL은 UNIQUE 중복으로 치지 않는다.
    pending_team_id  BIGINT GENERATED ALWAYS AS (IF(status = 'PENDING', team_id, NULL)) STORED,
    PRIMARY KEY (id),
    UNIQUE KEY uk_team_verification_pending (pending_team_id),
    KEY idx_team_verification_team (team_id, created_at),
    KEY idx_team_verification_queue (status, created_at),
    CONSTRAINT fk_team_verification_team FOREIGN KEY (team_id) REFERENCES team (id),
    CONSTRAINT fk_team_verification_file FOREIGN KEY (proof_file_id) REFERENCES uploaded_file (id),
    CONSTRAINT fk_team_verification_reviewer FOREIGN KEY (reviewed_by) REFERENCES member (id),
    CONSTRAINT ck_team_verification_district
        CHECK (requested_type <> 'DISTRICT' OR (proof_file_id IS NOT NULL AND district_office IS NOT NULL)),
    CONSTRAINT ck_team_verification_reject
        CHECK (status <> 'REJECTED' OR reject_reason IS NOT NULL)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

-- ---------------------------------------------------------------------
-- 구장·인증 도메인
-- ---------------------------------------------------------------------

CREATE TABLE stadium (
    id           BIGINT          NOT NULL AUTO_INCREMENT,
    external_id  VARCHAR(50)     NULL     COMMENT '공공데이터 원본 ID, 배치 upsert 기준',
    name         VARCHAR(100)    NOT NULL,
    address      VARCHAR(200)    NOT NULL,
    region_code  CHAR(5)         NOT NULL,
    latitude     DECIMAL(10, 7)  NOT NULL,
    longitude    DECIMAL(10, 7)  NOT NULL,
    surface      VARCHAR(20)     NULL     COMMENT 'NATURAL, ARTIFICIAL',
    size_info    VARCHAR(50)     NULL,
    source       VARCHAR(20)     NOT NULL COMMENT 'PUBLIC_DATA, USER_REPORT',
    status       VARCHAR(20)     NOT NULL COMMENT 'OPEN, CLOSED',
    created_at   DATETIME(6)     NOT NULL,
    updated_at   DATETIME(6)     NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uk_stadium_external_id (external_id),
    KEY idx_stadium_region (region_code, status),
    KEY idx_stadium_name (name),
    CONSTRAINT fk_stadium_region FOREIGN KEY (region_code) REFERENCES region (code)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE stadium_report (
    id           BIGINT          NOT NULL AUTO_INCREMENT,
    reporter_id  BIGINT          NOT NULL,
    name         VARCHAR(100)    NOT NULL,
    address      VARCHAR(200)    NOT NULL,
    region_code  CHAR(5)         NOT NULL,
    latitude     DECIMAL(10, 7)  NULL,
    longitude    DECIMAL(10, 7)  NULL,
    status       VARCHAR(20)     NOT NULL COMMENT 'PENDING, APPROVED, REJECTED',
    stadium_id   BIGINT          NULL     COMMENT '승인되어 생성된 구장',
    reviewed_by  BIGINT          NULL,
    reviewed_at  DATETIME(6)     NULL,
    created_at   DATETIME(6)     NOT NULL,
    updated_at   DATETIME(6)     NOT NULL,
    PRIMARY KEY (id),
    KEY idx_stadium_report_queue (status, created_at),
    CONSTRAINT fk_stadium_report_reporter FOREIGN KEY (reporter_id) REFERENCES member (id),
    CONSTRAINT fk_stadium_report_region FOREIGN KEY (region_code) REFERENCES region (code),
    CONSTRAINT fk_stadium_report_stadium FOREIGN KEY (stadium_id) REFERENCES stadium (id),
    CONSTRAINT fk_stadium_report_reviewer FOREIGN KEY (reviewed_by) REFERENCES member (id)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

-- 구장 예약 증빙. "같은 구장·날짜에 겹치는 시간대 승인 1건"은 범위 조건이라
-- UNIQUE로 표현할 수 없다 → 애플리케이션에서 Redisson 락(lock:slot:{stadiumId}:{date}) + 아래 인덱스로 검사.
CREATE TABLE booking_proof (
    id             BIGINT       NOT NULL AUTO_INCREMENT,
    team_id        BIGINT       NOT NULL,
    stadium_id     BIGINT       NOT NULL,
    match_date     DATE         NOT NULL,
    start_time     TIME         NOT NULL,
    end_time       TIME         NOT NULL,
    proof_file_id  BIGINT       NOT NULL,
    status         VARCHAR(20)  NOT NULL COMMENT 'PENDING, APPROVED, REJECTED, CANCELLED',
    reject_reason  VARCHAR(200) NULL,
    reviewed_by    BIGINT       NULL,
    reviewed_at    DATETIME(6)  NULL,
    created_at     DATETIME(6)  NOT NULL,
    updated_at     DATETIME(6)  NOT NULL,
    PRIMARY KEY (id),
    KEY idx_booking_proof_slot (stadium_id, match_date, status),
    KEY idx_booking_proof_team (team_id, status),
    KEY idx_booking_proof_queue (status, created_at),
    CONSTRAINT fk_booking_proof_team FOREIGN KEY (team_id) REFERENCES team (id),
    CONSTRAINT fk_booking_proof_stadium FOREIGN KEY (stadium_id) REFERENCES stadium (id),
    CONSTRAINT fk_booking_proof_file FOREIGN KEY (proof_file_id) REFERENCES uploaded_file (id),
    CONSTRAINT fk_booking_proof_reviewer FOREIGN KEY (reviewed_by) REFERENCES member (id),
    CONSTRAINT ck_booking_proof_time CHECK (end_time > start_time),
    CONSTRAINT ck_booking_proof_reject CHECK (status <> 'REJECTED' OR reject_reason IS NOT NULL)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

-- ---------------------------------------------------------------------
-- 매치·평가 도메인
-- ---------------------------------------------------------------------

-- 매치글. 구장·지역·일시는 booking_proof에서 복사한 의도적 반정규화(검색 인덱스용).
CREATE TABLE match_post (
    id                BIGINT       NOT NULL AUTO_INCREMENT,
    booking_proof_id  BIGINT       NOT NULL,
    team_id           BIGINT       NOT NULL,
    stadium_id        BIGINT       NOT NULL,
    region_code       CHAR(5)      NOT NULL,
    match_date        DATE         NOT NULL,
    start_time        TIME         NOT NULL,
    end_time          TIME         NOT NULL,
    match_format      VARCHAR(20)  NOT NULL COMMENT 'ELEVEN, FUTSAL_6, FUTSAL_5 ...',
    min_skill         TINYINT      NOT NULL,
    max_skill         TINYINT      NOT NULL,
    cost_share        VARCHAR(20)  NOT NULL COMMENT 'SPLIT, HOME_PAYS, AWAY_PAYS',
    intro             VARCHAR(100) NULL,
    status            VARCHAR(20)  NOT NULL COMMENT 'RECRUITING, MATCHED, CANCELLED, CLOSED',
    request_count     INT          NOT NULL DEFAULT 0,
    version           BIGINT       NOT NULL DEFAULT 0 COMMENT '@Version, 글 수정 충돌 방지',
    created_at        DATETIME(6)  NOT NULL,
    updated_at        DATETIME(6)  NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uk_match_post_booking_proof (booking_proof_id),
    -- 조건 검색 + 커서 페이징: 등치(status, region) → 범위(match_date) → ICP 필터(start_time) → 커서 동률(id)
    KEY idx_match_post_search (status, region_code, match_date, start_time, id),
    KEY idx_match_post_stadium (stadium_id, match_date),
    KEY idx_match_post_team (team_id, status),
    CONSTRAINT fk_match_post_booking_proof FOREIGN KEY (booking_proof_id) REFERENCES booking_proof (id),
    CONSTRAINT fk_match_post_team FOREIGN KEY (team_id) REFERENCES team (id),
    CONSTRAINT fk_match_post_stadium FOREIGN KEY (stadium_id) REFERENCES stadium (id),
    CONSTRAINT fk_match_post_region FOREIGN KEY (region_code) REFERENCES region (code),
    CONSTRAINT ck_match_post_skill CHECK (min_skill BETWEEN 1 AND 4 AND max_skill BETWEEN 1 AND 4 AND min_skill <= max_skill),
    CONSTRAINT ck_match_post_time CHECK (end_time > start_time)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE match_request (
    id                 BIGINT       NOT NULL AUTO_INCREMENT,
    match_post_id      BIGINT       NOT NULL,
    applicant_team_id  BIGINT       NOT NULL,
    message            VARCHAR(200) NULL,
    status             VARCHAR(20)  NOT NULL COMMENT 'PENDING, ACCEPTED, REJECTED, CANCELLED',
    decided_at         DATETIME(6)  NULL,
    created_at         DATETIME(6)  NOT NULL,
    updated_at         DATETIME(6)  NOT NULL,
    PRIMARY KEY (id),
    -- 한 팀은 한 글에 한 번만. 재신청은 기존 행을 PENDING으로 되돌린다.
    UNIQUE KEY uk_match_request_post_team (match_post_id, applicant_team_id),
    KEY idx_match_request_team (applicant_team_id, status),
    CONSTRAINT fk_match_request_post FOREIGN KEY (match_post_id) REFERENCES match_post (id),
    CONSTRAINT fk_match_request_team FOREIGN KEY (applicant_team_id) REFERENCES team (id)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

-- 확정된 경기. MATCH는 예약어라 matches.
CREATE TABLE matches (
    id                    BIGINT      NOT NULL AUTO_INCREMENT,
    match_post_id         BIGINT      NOT NULL,
    match_request_id      BIGINT      NOT NULL,
    home_team_id          BIGINT      NOT NULL COMMENT '작성 팀',
    away_team_id          BIGINT      NOT NULL COMMENT '신청 팀',
    stadium_id            BIGINT      NOT NULL,
    match_date            DATE        NOT NULL,
    start_time            TIME        NOT NULL,
    end_time              TIME        NOT NULL,
    cancel_deadline       DATETIME(6) NOT NULL COMMENT '시작 - 48시간',
    review_deadline       DATETIME(6) NOT NULL COMMENT '종료 + 72시간',
    status                VARCHAR(20) NOT NULL COMMENT 'SCHEDULED, COMPLETED, CANCELLED, NO_SHOW',
    cancelled_by_team_id  BIGINT      NULL,
    cancelled_at          DATETIME(6) NULL,
    late_cancel           BOOLEAN     NOT NULL DEFAULT FALSE,
    review_revealed_at    DATETIME(6) NULL     COMMENT '블라인드 평가 공개 시각',
    created_at            DATETIME(6) NOT NULL,
    updated_at            DATETIME(6) NOT NULL,
    -- 동시 수락의 최후 방어선: 글 하나당 "살아 있는(취소 안 된)" 경기는 1건.
    -- 취소된 경기는 NULL이 되어 같은 글로 재매칭이 가능하다.
    active_post_key       BIGINT GENERATED ALWAYS AS (IF(status <> 'CANCELLED', match_post_id, NULL)) STORED,
    PRIMARY KEY (id),
    UNIQUE KEY uk_matches_request (match_request_id),
    UNIQUE KEY uk_matches_active_post (active_post_key),
    KEY idx_matches_post (match_post_id),
    -- 같은 시간대 확정 경기 중복 검사 / 팀 일정. OR 조건 대신 두 인덱스로 나눠 조회.
    KEY idx_matches_home (home_team_id, match_date),
    KEY idx_matches_away (away_team_id, match_date),
    KEY idx_matches_scheduler (status, review_deadline),
    CONSTRAINT fk_matches_post FOREIGN KEY (match_post_id) REFERENCES match_post (id),
    CONSTRAINT fk_matches_request FOREIGN KEY (match_request_id) REFERENCES match_request (id),
    CONSTRAINT fk_matches_home FOREIGN KEY (home_team_id) REFERENCES team (id),
    CONSTRAINT fk_matches_away FOREIGN KEY (away_team_id) REFERENCES team (id),
    CONSTRAINT fk_matches_stadium FOREIGN KEY (stadium_id) REFERENCES stadium (id),
    CONSTRAINT fk_matches_cancelled_by FOREIGN KEY (cancelled_by_team_id) REFERENCES team (id),
    CONSTRAINT ck_matches_teams CHECK (home_team_id <> away_team_id),
    CONSTRAINT ck_matches_time CHECK (end_time > start_time)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE review (
    id                BIGINT       NOT NULL AUTO_INCREMENT,
    match_id          BIGINT       NOT NULL,
    reviewer_team_id  BIGINT       NOT NULL,
    reviewee_team_id  BIGINT       NOT NULL,
    skill_level       TINYINT      NOT NULL COMMENT '상대 실력 등급 1~4',
    manner_score      TINYINT      NOT NULL COMMENT '1~5',
    no_show           BOOLEAN      NOT NULL,
    comment           VARCHAR(300) NULL,
    created_at        DATETIME(6)  NOT NULL,
    updated_at        DATETIME(6)  NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uk_review_match_reviewer (match_id, reviewer_team_id),
    KEY idx_review_reviewee (reviewee_team_id, created_at),
    CONSTRAINT fk_review_match FOREIGN KEY (match_id) REFERENCES matches (id),
    CONSTRAINT fk_review_reviewer FOREIGN KEY (reviewer_team_id) REFERENCES team (id),
    CONSTRAINT fk_review_reviewee FOREIGN KEY (reviewee_team_id) REFERENCES team (id),
    CONSTRAINT ck_review_skill CHECK (skill_level BETWEEN 1 AND 4),
    CONSTRAINT ck_review_manner CHECK (manner_score BETWEEN 1 AND 5),
    CONSTRAINT ck_review_teams CHECK (reviewer_team_id <> reviewee_team_id)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;
