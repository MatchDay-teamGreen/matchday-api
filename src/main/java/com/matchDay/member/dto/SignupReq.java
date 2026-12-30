package com.matchDay.member.dto;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Getter;
import lombok.NoArgsConstructor;

@Getter
@AllArgsConstructor
@NoArgsConstructor
@Builder
public class SignupReq {
    private String email;
    private String password;
    private String checkPassword;
    private String nickname;
    private String phone;

}
