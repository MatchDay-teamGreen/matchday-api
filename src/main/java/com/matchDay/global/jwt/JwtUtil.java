package com.matchDay.global.jwt;

import com.matchDay.global.exception.BusinessException;
import com.matchDay.member.domain.enums.Role;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.ExpiredJwtException;
import io.jsonwebtoken.JwtBuilder;
import io.jsonwebtoken.JwtException;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.springframework.stereotype.Component;
import org.springframework.util.StringUtils;

import javax.crypto.SecretKey;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.util.Date;
import java.util.UUID;

@Component
public class JwtUtil {

    private static final String CLAIM_TYPE = "type";
    private static final String CLAIM_ROLE = "role";

    private final SecretKey signingKey;
    private final JwtProperties properties;

    // 키를 여기서 만들기 때문에, secret이 없거나 32바이트보다 짧으면 서버가 아예 안 뜬다
    public JwtUtil(JwtProperties properties) {
        if (!StringUtils.hasText(properties.secret())) {
            throw new IllegalStateException("jwt.secret 이 없습니다. application-private.yml 에 추가하세요.");
        }
        this.signingKey = Keys.hmacShaKeyFor(properties.secret().getBytes(StandardCharsets.UTF_8));
        this.properties = properties;
    }

    public String createAccessToken(Long memberId, Role role) {
        return tokenBuilder(memberId, TokenType.ACCESS, properties.accessTokenValidity())
                .claim(CLAIM_ROLE, role.name())
                .compact();
    }

    public String createRefreshToken(Long memberId) {
        return tokenBuilder(memberId, TokenType.REFRESH, properties.refreshTokenValidity())
                // 같은 초에 두 번 발급해도 서로 다른 토큰이 되게 한다
                .id(UUID.randomUUID().toString())
                .compact();
    }

    // 서명, 만료, 토큰 종류를 모두 확인하고 내용을 꺼낸다
    public Claims parse(String token, TokenType expectedType) {
        try {
            return Jwts.parser()
                    .verifyWith(signingKey)
                    .require(CLAIM_TYPE, expectedType.name())
                    .build()
                    .parseSignedClaims(token)
                    .getPayload();
        } catch (ExpiredJwtException e) {
            throw new BusinessException(JwtErrorCode.TOKEN_EXPIRED);
        } catch (JwtException | IllegalArgumentException e) {
            throw new BusinessException(JwtErrorCode.TOKEN_INVALID);
        }
    }

    public Long getMemberId(Claims claims) {
        return Long.valueOf(claims.getSubject());
    }

    public Role getRole(Claims claims) {
        return Role.valueOf(claims.get(CLAIM_ROLE, String.class));
    }

    private JwtBuilder tokenBuilder(Long memberId, TokenType type, Duration validity) {
        Instant now = Instant.now();
        return Jwts.builder()
                .subject(memberId.toString())
                .claim(CLAIM_TYPE, type.name())
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plus(validity)))
                .signWith(signingKey, Jwts.SIG.HS256);
    }
}
