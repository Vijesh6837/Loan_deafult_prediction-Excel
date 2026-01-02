create database bank;
use bank;

show tables;
select * from customers;
select * from loans;
select * from deposits;
select * from fact;

-- xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx

-- TASK 1 ---> Get Customer history
 
 delimiter //
create procedure customer_history (in customer_details int)
begin
select count(customer_id) as total_customers , count(loan_id) as total_loans, count(dep_no) as total_deposits from fact;
with cus_loan as
(select c.*, l.loan_id,l.loan_no, l.loan_type, l.loan_sanctioned, no_emi, loan_rate, monthly_inst, pending_emi
from customers c
left join loans l on  c.customer_id = l.customer_id)
select cus_loan.*, d.dep_no,d.fd, d.dep_rate ,d.int_amt from cus_loan 
left join deposits d on cus_loan.customer_id = d.customer_id
where cus_loan.customer_id = customer_details;
end //
 delimiter ;

call customer_history(9020);

drop procedure customer_history;

-- xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx

-- TASK 2 ---> Get Customer having only account

delimiter //
create procedure customer_acc_only ()
begin
select *,count(customer_id) over() as acc_only_customers from customers where customer_id in 
(select customer_id from (select * from fact where loan_id is null and dep_no is null)as no_service);
end //
delimiter ;

call customer_acc_only();

drop procedure customer_acc_only;

-- xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx

-- TASK 3 ---> Get loan eligibility 
select * from fact;
alter table fact change column loan_outstanding loan_sanctioned int;
alter table fact add loan_outstanding int after loan_sanctioned;
alter table fact add remainig_loan int after pending_emi;

update fact set remainig_loan = (pending_emi*monthly_inst);
update fact set loan_outstanding = round(loan_sanctioned+loan_sanctioned*(loan_rate/100));
      

insert into fact values
(9101, 30, 100000,	80000,'2022-03-29',125321,750, 8001, 89101,0, 600000,672000,60,12,11200,8,89600,null,0,0,0,0);

      
delimiter //
create procedure loan_eligibility(
in e_customer_id int, in e_loan_type varchar (50), in e_asset_value decimal (10,2), out loan_eligible varchar(100))
begin
declare e_age int;
declare e_cibil int;
declare ann_income int;
declare month_income double;
declare current_loans int;
declare tot_loans int;
declare emi_outst int;
declare tot_deposits int;

select max(age),max(cibil_score), max(annual_income), max(monthly_income), count(loan_no),sum(remaining_loan), sum(pending_emi), sum(fd) 
into e_age,e_cibil,ann_income,month_income,current_loans,tot_loans,emi_outst,tot_deposits from fact f
where f.customer_id = e_customer_id group by e_customer_id;

if e_cibil <450 then set loan_eligible = 'Ineligible - Poor cibil score';
elseif e_age >=50 then set loan_eligible = 'Not eligible based on age';
elseif ann_income = 0 then set loan_eligible = 'Ineligible - No income';
elseif current_loans >= 2 then set loan_eligible = 'Ineligible - Loans_outstanding ';
elseif emi_outst >=15 then set loan_eligible = 'Ineligible - EMI pending';
else
case 

when e_loan_type = 'Vehicle' and e_asset_value/month_income <= ((ann_income-tot_loans)/month_income)
then set loan_eligible = concat('Vehicle loan eligible upto ', e_asset_value);
when e_loan_type = 'Personal' and e_asset_value = ann_income*0.60 
then set loan_eligible = concat('Personal loan eligible upto ', e_asset_value);
when e_loan_type = 'Gold' and  e_asset_value <= ann_income
then set loan_eligible = concat('Gold loan eligible upto ', e_asset_value);
when e_loan_type = 'Property' and  e_asset_value*0.75 <= ann_income*5
then set loan_eligible = concat('Property loan eligible upto ', e_asset_value*0.75);
when e_loan_type = 'Education' and  e_asset_value between 100000 and 800000 
then set loan_eligible = concat('Education loan eligible upto ', e_asset_value);
else set loan_eligible = 'Not eligible';
end case;
if loan_eligible like '%Not eligible%' and tot_deposits > 1.5*e_asset_value then set loan_eligible = concat('Loan against fd available');
end if;

end if;
end//
delimiter ;

call loan_eligibility(9036,'Personal',200000,@loan_eligible);
select @loan_eligible;

call loan_eligibility(9101,'Vehicle',5000,@loan_eligible);
select @loan_eligible;

drop procedure loan_eligibility;
 
-- xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx

-- Task 4 - EMI payment update

select * from  loans;
select * from  customers;

insert into customers values
(9101, 'Shankar', 30, 'Male', 'A9101', 'Employed', 100000, 80000, 'Owned', '2022-03-29', 125321, 750);

insert into loans values
(9101, 8001, 89101,'Personal',0, 600000,60,12,10000,8);

update loans set remaining_loan = (pending_emi*monthly_inst);
update loans set loan_outstanding = round(loan_sanctioned+loan_sanctioned*(loan_rate/100));

create table transactions (customer_id int, loan_id int, loan_no int, emi_amt int, trans_id int, trans_date date);
create table loan_payment_status (customer_id int, trans_id int,remarks varchar(50));

delimiter //
create trigger emi_payment before insert on transactions for each row
begin
declare emi_value int;
declare e_lamt int;
declare e_lrate int;
declare e_emi int;
declare e_rem_amt int;

select monthly_inst, remaining_loan into emi_value, e_rem_amt from loans where loan_no = new.loan_no;

if new.emi_amt - emi_value = 0 then insert into loan_payment_status (customer_id, trans_id,remarks)
values (new.customer_id,new.trans_id,'Loan completed');
delete from loans where customer_id = new.customer_id;
delete from fact where customer_id = new.customer_id;

elseif new.emi_amt = emi_value then
update loans  set pending_emi = pending_emi - 1 where loan_no = new.loan_no;
insert into loan_payment_status (customer_id, trans_id, remarks)
values (new.customer_id,new.trans_id,'Success');

update loans set remaining_loan = (pending_emi*monthly_inst);
elseif new.emi_amt < emi_value then 
insert into loan_payment_status (customer_id, trans_id,remarks)
values (new.customer_id,new.trans_id,'Failed');
end if;
end//
delimiter ;


insert into transactions values
(9101,8001,89101,11200,7101,'2023-09-29');

insert into transactions values
(9101,8001,89101,11000,7102,'2023-09-29');

insert into transactions values
(9102,8001,89102,11200,7103,'2023-09-29');

select * from transactions;

select * from loan_payment_status;

select*from customers;
select * from loans;
select * from fact where customer_id=9102;
select * from loans where customer_id = 9102;


insert into customers values
(9102, 'Shankar', 30, 'Male', 'A9102', 'Employed', 100000, 80000, 'Owned', '2022-03-29', 125321, 750);

insert into loans values
(9102, 8001, 89102,'Personal',0, 600000,672000,60,12,11200,1,11200);

insert into fact values
(9102, 30, 100000,	80000,'2022-03-29',125321, 8001, 89102,0, 600000,672000,60,12,11200,1,11200,null,0,0,0,750);


drop trigger emi_payment;


-- xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
select c.*, l.*,d.*
from customers c
left join loans l on  c.customer_id = l.customer_id
left join deposits d on c.customer_id = d.customer_id;