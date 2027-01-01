package com.matchDay.global.jwt;

import com.matchDay.global.exception.BusinessException;
import com.matchDay.member.domain.enums.Role;
import io.jsonwebtoken.Claims;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;

import java.time.Duration;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

// DB 없이 JWT 관련 빈만 띄운다. 만료 시간은 실제 application.yml 값을 읽는다.
@SpringBootTest(
        classes = {JwtConfig.class, JwtUtil.class},
        properties = "jwt.secret=" + JwtUtilTest.SECRET)
class JwtUtilTest {

    static final String SECRET = "test-only-secret-test-only-secret-1234";

    @Autowired
    JwtUtil jwtUtil;

    @Test
    @DisplayName("access 토큰에 회원 id와 role이 담기고 30분 뒤 만료된다")
    void accessToken() {
        Claims claims = jwtUtil.parse(jwtUtil.createAccessToken(1L, Role.USER), TokenType.ACCESS);

        assertThat(jwtUtil.getMemberId(claims)).isEqualTo(1L);
        assertThat(jwtUtil.getRole(claims)).isEqualTo(Role.USER);
        assertThat(validity(claims)).isEqualTo(Duration.ofMinutes(30));
    }

    @Test
    @DisplayName("refresh 토큰은 14일짜리이고, 연달아 발급해도 서로 다르다")
    void refreshToken() {
        String first = jwtUtil.createRefreshToken(1L);
        String second = jwtUtil.createRefreshToken(1L);

        assertThat(first).isNotEqualTo(second);
        assertThat(validity(jwtUtil.parse(first, TokenType.REFRESH))).isEqualTo(Duration.ofDays(14));
    }

    @Test
    @DisplayName("refresh와 access는 서로의 자리에 쓸 수 없다")
    void wrongType() {
        assertError(jwtUtil, jwtUtil.createRefreshToken(1L), TokenType.ACCESS, JwtErrorCode.TOKEN_INVALID);
        assertError(jwtUtil, jwtUtil.createAccessToken(1L, Role.USER), TokenType.REFRESH, JwtErrorCode.TOKEN_INVALID);
    }

    @Test
    @DisplayName("만료된 토큰은 TOKEN_EXPIRED")
    void expired() {
        JwtUtil expiredUtil = util(SECRET, Duration.ofMinutes(-1));

        assertError(jwtUtil, expiredUtil.createAccessToken(1L, Role.USER), TokenType.ACCESS, JwtErrorCode.TOKEN_EXPIRED);
    }

    @Test
    @DisplayName("다른 키로 서명했거나 형식이 깨진 토큰은 TOKEN_INVALID")
    void forged() {
        JwtUtil attacker = util("attacker-secret-attacker-secret-1234", Duration.ofMinutes(30));

        assertError(jwtUtil, attacker.createAccessToken(1L, Role.ADMIN), TokenType.ACCESS, JwtErrorCode.TOKEN_INVALID);
        assertError(jwtUtil, "not-a-jwt", TokenType.ACCESS, JwtErrorCode.TOKEN_INVALID);
        assertError(jwtUtil, null, TokenType.ACCESS, JwtErrorCode.TOKEN_INVALID);
    }

    @Test
    @DisplayName("secret이 없거나 짧으면 생성할 때 바로 실패한다")
    void badSecret() {
        assertThatThrownBy(() -> util(null, Duration.ofMinutes(30))).hasMessageContaining("jwt.secret");
        assertThatThrownBy(() -> util("short", Duration.ofMinutes(30))).isInstanceOf(RuntimeException.class);
    }

    private static JwtUtil util(String secret, Duration accessValidity) {
        return new JwtUtil(new JwtProperties(secret, accessValidity, Duration.ofDays(14)));
    }

    private static Duration validity(Claims claims) {
        return Duration.between(claims.getIssuedAt().toInstant(), claims.getExpiration().toInstant());
    }

    private static void assertError(JwtUtil util, String token, TokenType type, JwtErrorCode expected) {
        assertThatThrownBy(() -> util.parse(token, type))
                .isInstanceOfSatisfying(BusinessException.class,
                        e -> assertThat(e.getErrorCode()).isEqualTo(expected));
    }
}
