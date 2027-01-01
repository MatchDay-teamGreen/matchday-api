package com.matchDay.member.service;

import com.matchDay.global.exception.BusinessException;
import com.matchDay.member.domain.Member;
import com.matchDay.member.dto.SignupReq;
import com.matchDay.member.exception.AuthErrorCode;
import com.matchDay.member.repository.MemberRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;


@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class AuthService {
    private final MemberRepository memberRepository;
    private final PasswordEncoder passwordEncoder;

    @Transactional
    public Long signup(SignupReq request) {
        if (memberRepository.existsByEmail(request.getEmail())) {
            throw new BusinessException(AuthErrorCode.DUPLICATE_EMAIL);
        } else if (memberRepository.existsByNickname(request.getNickname())) {
            throw new BusinessException(AuthErrorCode.DUPLICATE_NICKNAME);
        } else if (!request.getCheckPassword().equals(request.getPassword())) {
            throw new BusinessException(AuthErrorCode.PASSWORD_MISMATCH);
        }
        String encode = passwordEncoder.encode(request.getPassword());


        Member member = new Member(request.getEmail(),
                encode,
                request.getNickname(),
                request.getPhone());

        member = memberRepository.save(member);

        return member.getId();
    }

}
