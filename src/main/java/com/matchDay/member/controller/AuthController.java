package com.matchDay.member.controller;

import com.matchDay.member.dto.SignupReq;
import com.matchDay.member.service.AuthService;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequiredArgsConstructor
public class AuthController {

    private AuthService authService;

    @PostMapping("/api/v1/auth/signup")
    public ResponseEntity<?> signup (@RequestBody SignupReq signupReq) {

        return null;
    }
}
