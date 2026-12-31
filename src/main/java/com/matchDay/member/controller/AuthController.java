package com.matchDay.member.controller;

import com.matchDay.member.dto.SignupReq;
import com.matchDay.member.service.AuthService;
import lombok.AllArgsConstructor;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.HttpStatusCode;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequiredArgsConstructor
public class AuthController {

    private final AuthService authService;

    @PostMapping("/api/v1/auth/signup")
    public ResponseEntity<Long> signup (@RequestBody SignupReq signupReq) {
        Long memberId = authService.signup(signupReq);
        return ResponseEntity.status(HttpStatus.CREATED).body(memberId);
    }
}
