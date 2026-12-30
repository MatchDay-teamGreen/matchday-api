package com.matchDay.member.service;

import com.matchDay.member.domain.Member;
import com.matchDay.member.dto.SignupReq;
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
            throw new IllegalArgumentException("이미 사용 중인 이메일입니다.");
        } else if (memberRepository.existsByNickname(request.getNickname())) {
            throw new IllegalArgumentException("이미 사용 중인 닉네임입니다.");
        } else if(!request.getCheckPassword().equals(request.getPassword())) {
            throw new IllegalArgumentException("비밀번호가 일치하지않습니다.");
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
