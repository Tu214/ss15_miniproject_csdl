CREATE DATABASE ss15_social_network_db;
USE ss15_social_network_db;

-- 1. TABLE USERS

CREATE TABLE users (
    user_id INT PRIMARY KEY AUTO_INCREMENT,
    username VARCHAR(50) NOT NULL UNIQUE,
    password VARCHAR(255) NOT NULL,
    email VARCHAR(100) NOT NULL UNIQUE,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);


-- 2. TABLE POSTS

CREATE TABLE posts (
    post_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT NOT NULL,
    content TEXT NOT NULL,

    like_count INT DEFAULT 0,
    comment_count INT DEFAULT 0,

    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_posts_users
    FOREIGN KEY (user_id)
    REFERENCES users(user_id)
);

-- FULLTEXT SEARCH

ALTER TABLE posts
ADD FULLTEXT(content);

-- 3. TABLE COMMENTS

CREATE TABLE comments (
    comment_id INT PRIMARY KEY AUTO_INCREMENT,
    post_id INT NOT NULL,
    user_id INT NOT NULL,
    content TEXT NOT NULL,

    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_comments_posts
    FOREIGN KEY (post_id)
    REFERENCES posts(post_id),

    CONSTRAINT fk_comments_users
    FOREIGN KEY (user_id)
    REFERENCES users(user_id)
);


-- 4. TABLE LIKES

CREATE TABLE likes (
    like_id INT PRIMARY KEY AUTO_INCREMENT,

    user_id INT NOT NULL,
    post_id INT NOT NULL,

    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT uq_user_post
    UNIQUE(user_id, post_id),

    CONSTRAINT fk_likes_users
    FOREIGN KEY (user_id)
    REFERENCES users(user_id),

    CONSTRAINT fk_likes_posts
    FOREIGN KEY (post_id)
    REFERENCES posts(post_id)
);


-- 5. TABLE FRIENDS

CREATE TABLE friends (
    friendship_id INT PRIMARY KEY AUTO_INCREMENT,

    user_id INT NOT NULL,
    friend_id INT NOT NULL,

    status VARCHAR(20)
    CHECK(status IN ('pending', 'accepted')),

    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT chk_not_self_friend
    CHECK(user_id <> friend_id),

    CONSTRAINT fk_friends_user
    FOREIGN KEY (user_id)
    REFERENCES users(user_id),

    CONSTRAINT fk_friends_friend
    FOREIGN KEY (friend_id)
    REFERENCES users(user_id)
);


-- 6. TABLE POST LOGS

CREATE TABLE post_logs (
    log_id INT PRIMARY KEY AUTO_INCREMENT,
    post_id INT,
    post_content TEXT,
    deleted_at DATETIME DEFAULT CURRENT_TIMESTAMP
);


INSERT INTO users(username, password, email)
VALUES
('alice', '123456', 'alice@gmail.com'),
('bob', '123456', 'bob@gmail.com'),
('charlie', '123456', 'charlie@gmail.com');


INSERT INTO posts(user_id, content)
VALUES
(1, 'Hello everyone'),
(2, 'Learning MySQL'),
(3, 'Social network project');


INSERT INTO comments(post_id, user_id, content)
VALUES
(1, 2, 'Nice post'),
(1, 3, 'Very good');


INSERT INTO likes(user_id, post_id)
VALUES
(1, 2),
(2, 1),
(3, 1);

INSERT INTO friends(user_id, friend_id, status)
VALUES
(1, 2, 'accepted'),
(1, 3, 'pending');

-- Chức năng 1: Khung nhìn Hồ sơ
create view view_user_info
as select user_id, username, email, created_at 
from users;
select * from view_user_info;

-- Chức năng 2: Đăng ký tài khoản
delimiter $$
create procedure sp_add_user (
	in p_username varchar(50),
    in p_password varchar(255),
    in p_email varchar(100)
)

begin
	declare v_username_count int;
    declare v_email_count int;
    
    select count(*) into v_username_count
    from users
    where username = p_username;
    
    select count(*) into v_email_count
    from users
    where email = p_email;
    if v_username_count > 0 and v_email_count > 0 then
		signal sqlstate '45000'
        set message_text = 'Lỗi: tên đăng nhập và email đã tồn tại';
    elseif v_username_count > 0 then
		signal sqlstate '45000'
        set message_text = 'Lỗi: tên đăng nhập đã tồn tại';
	elseif v_email_count > 0 then
		signal sqlstate '45000'
        set message_text = 'Lỗi: email đã tồn tại';
	else 
		insert into users(username, password, email)
        values (p_username, p_password, p_email);
    end if;
end $$
delimiter ; 

call sp_add_user('alice', '123456', 'alice@gmail.com');

-- Chức năng 3
delimiter $$
create trigger tg_after_like_insert
after insert
on likes
for each row
begin
	update posts
    set like_count = like_count + 1
    where post_id = new.post_id;
end $$
delimiter ;

delimiter $$
create trigger tg_after_like_insert
after delete
on likes
for each row
begin
	update posts
    set like_count = 
    case
		when like_count > 0 
        then like_count - 1
        else 0
	end
    where post_id = old.post_id;
end $$
delimiter ;

delimiter $$
create trigger tg_after_comment_insert
after insert
on comments
for each row
begin
	update posts
    set comment_count = comment_count + 1
    where post_id = new.post_id;
end $$
delimiter ;

delimiter $$
create trigger tg_after_comment_delete
after delete
on comments
for each row
begin
	update posts
    set comment_count = 
    case
		when comment_count > 0 
        then comment_count - 1
        else 0
	end
    where post_id = old.post_id;
end $$
delimiter ;

delimiter //
create procedure sp_user_activity_report()
begin
    select 
        u.user_id,
        u.username,
        u.email,
        count( p.post_id) as total_posts,
        count( l.like_id) as total_likes_given,
        count( c.comment_id) as total_comments_written
    from users u
    left join posts p on u.user_id = p.user_id
    left join likes l on u.user_id = l.user_id
    left join comments c on u.user_id = c.user_id
    group by 
        u.user_id, 
        u.username, 
        u.email;
end //

delimiter ;
call sp_user_activity_report();

delimiter //

create procedure sp_delete_user(
    in p_user_id int
)
begin
	set sql_safe_updates = 0;
    start transaction;
	-- xóa ở các bảng con (likes, comments, friends)
    delete from likes where user_id = p_user_id or post_id in (select post_id from posts where user_id = p_user_id);
    delete from comments where user_id = p_user_id or post_id in (select post_id from posts where user_id = p_user_id);
    delete from friends where user_id = p_user_id or friend_id = p_user_id;

    -- xóa bài viết của user
    delete from posts where user_id = p_user_id;

    -- xóa chính user đó
    delete from users where user_id = p_user_id;
    commit;

    select 'đã xóa thành công người dùng và các dữ liệu liên quan' as result;
end //

delimiter ;

call sp_delete_user(1);

delimiter //

create trigger tg_before_friend_insert
before insert on friends
for each row
begin
    -- 1. lỗi tự kết bạn với chính mình
    if new.user_id = new.friend_id then
        signal sqlstate '45000'
        set message_text = 'lỗi: bạn không thể tự kết bạn với chính mình';
    end if;

    -- 2. lỗi trùng lặp dữ liệu (đã có lời mời hoặc đã là bạn bè theo chiều xuôi)
    if (select count(*) from friends 
        where user_id = new.user_id and friend_id = new.friend_id) > 0 then
        signal sqlstate '45000'
        set message_text = 'lỗi: yêu cầu kết bạn này đã tồn tại';
    end if;

    -- 3. lỗi lời mời đảo chiều (b gửi cho a trong khi đã có a gửi cho b)
    if (select count(*) from friends 
        where user_id = new.friend_id and friend_id = new.user_id) > 0 then
        signal sqlstate '45000'
        set message_text = 'lỗi: đã có một lời mời kết bạn chờ xử lý từ người này';
    end if;
end //

delimiter ;

-- thử tự kết bạn (lỗi 1)
insert into friends(user_id, friend_id, status) values (1, 1, 'pending');

-- thử gửi lại lời mời đã có (lỗi 2)
insert into friends(user_id, friend_id, status) values (1, 2, 'pending');

-- thử gửi lời mời ngược lại (lỗi 3)
-- nếu trước đó đã có (1, 3, 'pending') thì lệnh dưới sẽ bị chặn
insert into friends(user_id, friend_id, status) values (3, 1, 'pending');