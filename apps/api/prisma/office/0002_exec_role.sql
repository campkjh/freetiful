-- 사내 임원 직함(261208) — 사장 지정: CEO·COO·CTO·CMO·CPO·CFO·본부장. 사내 할 일 판(노션 탭)을 이사별로 묶는 데 쓴다.
-- 표시 이름은 nickname(예: 김정훈이사), 묶음 기준은 exec_role.
alter table office.office_members add column if not exists exec_role text;
alter table office.office_members drop constraint if exists office_members_exec_role_len;
alter table office.office_members add constraint office_members_exec_role_len check (exec_role is null or char_length(exec_role) between 1 and 20);
comment on column office.office_members.exec_role is '임원 직함(CEO·COO·CTO·CMO·CPO·CFO·본부장 …) — 사내 할 일 판 이사별 묶음(261208)';
