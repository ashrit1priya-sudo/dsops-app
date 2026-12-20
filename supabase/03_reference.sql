-- Reference data (ref schema). Places come from 02_geography.sql.


insert into ref.symptom(id,icd,name_en,name_hi,sms,sort) values
 ('fever','R50.9','Fever','बुखार','{FEVER,BUKHAR}',1),
 ('rash','R21','Rash','चकत्ते / दाने','{RASH,DANE}',2),
 ('bleeding','R58','Bleeding (gums, nose)','खून बहना (मसूड़े, नाक)','{BLEED,KHOON}',3),
 ('joint','M25.5','Joint pain','जोड़ों में दर्द','{JOINT,JOD}',4),
 ('headache','R51','Headache','सिरदर्द','{HEAD,SIR}',5),
 ('cough','R05','Cough','खांसी','{COUGH,KHANSI}',6),
 ('breath','R06.0','Breathlessness','सांस फूलना','{BREATH,SAANS}',7),
 ('diarrhoea','A09.9','Watery diarrhoea','पतले दस्त','{DIARR,DAST}',8),
 ('blood_stool','R19.5','Blood in stool','मल में खून','{BLOOD}',9),
 ('vomit','R11','Vomiting','उल्टी','{VOMIT,ULTI}',10),
 ('jaundice','R17','Jaundice (yellow eyes)','पीलिया (पीली आंखें)','{JAUND,PILIA}',11),
 ('fits','R56.8','Fits or unconsciousness','दौरे या बेहोशी','{FIT,BEHOSH}',12)
on conflict (id) do nothing;

insert into ref.syndrome(id,name_en,name_hi,icd,colour,threshold,window_hours,sort,note) values
 ('FE','Fever','बुखार','R50.9','#B7791F',12,72,1,'Fever without other signs; malaria, typhoid and others suspected'),
 ('FR','Fever with rash, bleeding or joint pain','बुखार के साथ दाने, खून या जोड़ों का दर्द','R50.9 R21','#C53030',5,72,2,'Dengue, chikungunya, measles suspected'),
 ('AD','Acute watery diarrhoea','तीव्र पतले दस्त','A09.9','#2B6CB0',6,48,3,'Cholera, gastroenteritis suspected'),
 ('BD','Bloody diarrhoea','खूनी दस्त','R19.5','#2C5282',4,72,4,'Dysentery suspected'),
 ('JA','Acute jaundice','तीव्र पीलिया','R17','#B7950B',3,168,5,'Hepatitis A or E suspected'),
 ('ILI','Influenza-like illness','फ्लू जैसी बीमारी','J11.1','#6B46C1',15,72,6,'Influenza, COVID-19 suspected'),
 ('SARI','Severe acute respiratory infection','गंभीर श्वसन संक्रमण','J22','#553C9A',3,72,7,'Needs hospital assessment'),
 ('AES','Acute encephalitis syndrome','तीव्र मस्तिष्क ज्वर','G04.9','#9B2C2C',1,24,8,'A single case is reported at once'),
 ('UN','Unusual illness (possible new syndrome)','असामान्य बीमारी','R69','#702459',3,168,9,'Symptoms match no known profile'),
 ('OT','Other illness','अन्य बीमारी','R69','#718096',99,72,10,'Not used for alerts')
on conflict (id) do nothing;

insert into ref.item(id,name,kind,unit) values
 ('ors','ORS packets','medicine','packets'),
 ('zinc','Zinc tablets','medicine','strips'),
 ('pcm','Paracetamol 500 mg','medicine','strips'),
 ('act','Artemether-lumefantrine (ACT)','medicine','courses'),
 ('cq','Chloroquine','medicine','courses'),
 ('doxy','Doxycycline','medicine','courses'),
 ('rl','Ringer lactate 500 ml','medicine','bottles'),
 ('ns1','Dengue NS1 rapid tests','test','tests'),
 ('mrdt','Malaria rapid tests','test','tests'),
 ('cholrdt','Cholera rapid tests','test','tests'),
 ('typhi','Typhoid rapid tests','test','tests'),
 ('h2s','Water-testing (H2S) kits','test','kits'),
 ('bleach','Bleaching powder','chemical','kg'),
 ('temephos','Larvicide (temephos)','chemical','litres'),
 ('fogger','Fogging machines','device','machines'),
 ('ppe','PPE kits','ppe','kits')
on conflict (id) do nothing;

insert into ref.condition(id,icd,name,syndrome_id,closure_days,test_item,treat_item,treat_qty,priority) values
 ('cholera','A00','Cholera','AD',10,'cholrdt','ors',4,true),
 ('typhoid','A01.0','Typhoid fever','FE',42,'typhi',null,1,true),
 ('gastro','A09','Infectious gastroenteritis','AD',10,null,'ors',2,true),
 ('dysentery','A03.9','Bacillary dysentery','BD',14,null,null,1,true),
 ('lepto','A27','Leptospirosis','FE',60,null,'doxy',1,true),
 ('scrub','A75.3','Scrub typhus','FE',42,null,'doxy',1,true),
 ('je','A83.0','Japanese encephalitis','AES',30,null,null,1,true),
 ('chik','A92.0','Chikungunya','FR',24,null,'pcm',1,true),
 ('dengue','A97','Dengue','FR',28,'ns1','pcm',1,true),
 ('measles','B05','Measles','FR',42,null,null,1,true),
 ('hepa','B15','Hepatitis A','JA',100,null,null,1,true),
 ('hepe','B17.2','Hepatitis E','JA',120,null,null,1,true),
 ('pf','B50','Malaria, falciparum','FE',28,'mrdt','act',1,true),
 ('pv','B51','Malaria, vivax','FE',28,'mrdt','cq',1,true),
 ('malaria','B54','Malaria, unspecified','FE',28,'mrdt','act',1,true),
 ('flu','J11','Influenza','ILI',8,null,null,1,true),
 ('covid','U07.1','COVID-19','ILI',28,null,null,1,true),
 ('unknown','R69','Unknown illness under investigation','UN',28,null,null,1,true)
on conflict (id) do nothing;

insert into ref.task_type(id,name,hours,checklist,supplies) values
 ('field_visit','Field investigation visit',24,'{"Visit the affected village","List all cases house to house","Check water sources and mosquito breeding","Collect samples if needed"}','[]'),
 ('sample','Collect and send samples',24,'{"Collect samples from suspected cases","Label each sample with the case ID","Send to the district lab with the form"}','[{"item":"ppe","qty":5}]'),
 ('case_search','Active case search',48,'{"Search house to house in the affected and nearby villages","Refer suspected cases to the CHC","Report each new case in the field app"}','[]'),
 ('treatment','Treatment camp',48,'{"Set up the camp at the school or panchayat building","Treat and record each patient","Refer severe cases"}','[{"item":"ors","qty":200},{"item":"zinc","qty":40},{"item":"pcm","qty":80}]'),
 ('vector','Vector control: fogging and larviciding',72,'{"Fog the affected villages","Treat breeding sites with larvicide","Remove standing water around houses"}','[{"item":"temephos","qty":5},{"item":"fogger","qty":1}]'),
 ('water','Water testing and chlorination',24,'{"Test the village water sources","Chlorinate wells and tanks","Close the source if contaminated"}','[{"item":"h2s","qty":20},{"item":"bleach","qty":25}]'),
 ('education','Health education',72,'{"Hold a meeting with the village","Explain symptoms to watch for and where to go","Share prevention advice"}','[]'),
 ('prevention','Prevention and stock-up',120,'{"Check stock at facilities in the block","Pre-position supplies","Brief Sahiyas on early signs"}','[]'),
 ('other','Other',48,'{}','[]')
on conflict (id) do nothing;

insert into ref.facility(id,district_id,block_id,name,kind,lat,lon) values
 ('DH-KHU','KHUNTI','KHU','Sadar Hospital Khunti','DH',23.0717,85.2789),
 ('LAB-KHU','KHUNTI','KHU','District Public Health Lab','LAB',23.0722,85.2801),
 ('STORE-KHU','KHUNTI','KHU','District Drug Store','STORE',23.0705,85.2770),
 ('CHC-MUR','KHUNTI','MUR','CHC Murhu','CHC',22.9763,85.2765),
 ('CHC-TOR','KHUNTI','TOR','CHC Torpa','CHC',22.9323,85.0934),
 ('CHC-KAR','KHUNTI','KAR','CHC Karra','CHC',23.1304,85.1264),
 ('CHC-RAN','KHUNTI','RAN','CHC Rania','CHC',22.7793,85.1045),
 ('CHC-ARK','KHUNTI','ARK','CHC Arki','CHC',23.0076,85.5323)
on conflict (id) do nothing;

-- Demo personas: every name is invented. Each presenter picks one at the demo sign-in screen.
insert into ref.persona(id,name,role,title,phone,facility_id,block_id,subcentre_ids,supervisor_id,lang,screen,sort) values
 ('sahiya-murhu','Sunita Munda','asha','Sahiya (ASHA), HSC Murhu','+91 90000 00101',null,'MUR','{MUR-1}','anm-murhu','hi','field',1),
 ('sahiya-saiko','Phulmani Kandulna','asha','Sahiya (ASHA), HSC Saiko','+91 90000 00102',null,'MUR','{MUR-2}','anm-murhu','hi','field',2),
 ('sahiya-tapkara','Basanti Oraon','asha','Sahiya (ASHA), HSC Tapkara','+91 90000 00103',null,'TOR','{TOR-1}','anm-murhu','hi','field',3),
 ('anm-murhu','Rekha Kumari','anm','ANM, Murhu block sub-centres','+91 90000 00111',null,'MUR','{MUR-1,MUR-2,MUR-3,MUR-4}','mo-murhu','hi','field',4),
 ('rrt-khunti','Manoj Horo','rrt','Rapid response team lead, Khunti','+91 90000 00121','DH-KHU','KHU','{}','dso-khunti','hi','field',5),
 ('mo-murhu','Dr Amit Toppo','mo','Medical officer, CHC Murhu','+91 90000 00131','CHC-MUR','MUR','{}','dho-khunti','en','facility',6),
 ('mo-torpa','Dr Seema Tirkey','mo','Medical officer, CHC Torpa','+91 90000 00132','CHC-TOR','TOR','{}','dho-khunti','en','facility',7),
 ('lab-khunti','Rajesh Mahto','lab','Laboratory technician, District Public Health Lab','+91 90000 00141','LAB-KHU',null,'{}','dso-khunti','en','facility',8),
 ('dso-khunti','Dr Neha Sinha','dso','District surveillance officer (IDSP), Khunti','+91 90000 00151',null,null,'{}','dho-khunti','en','cc',9),
 ('dho-khunti','Dr Prakash Lakra','dho','Civil Surgeon (district health officer), Khunti','+91 90000 00161',null,null,'{}','state-jh','en','cc',10),
 ('store-khunti','Anil Bhengra','store','Pharmacist, District Drug Store','+91 90000 00171','STORE-KHU',null,'{}','dho-khunti','en','cc',11),
 ('dc-khunti','Ravi Verma','exec','Deputy Commissioner, Khunti (view and comment)','+91 90000 00181',null,null,'{}',null,'en','cc',12),
 ('state-jh','Dr Kavita Singh','state','State surveillance officer, Jharkhand','+91 90000 00191',null,null,'{}',null,'en','cc',13),
 ('md-nhm','Anjali Rao','exec','Mission Director, NHM Jharkhand (view and comment)','+91 90000 00192',null,null,'{}',null,'en','cc',14),
 ('admin','eHealthFlex administrator','admin','Sets up the demo; sees no personal data',null,null,null,'{}',null,'en','admin',15)
on conflict (id) do nothing;

insert into ref.setting(key,value,label) values
 ('ack_minutes','120','Minutes to acknowledge an alert before it goes to the district health officer'),
 ('task_grace_minutes','60','Minutes after a task deadline before it goes to the district health officer'),
 ('spread_blocks','2','Blocks affected before an outbreak goes to the state'),
 ('spread_cases','25','Cases before an outbreak goes to the state'),
 ('stock_state_hours','12','Hours a stock shortage can stay open before it goes to the state'),
 ('fast_speed','120','Fast clock: demo minutes per real minute')
on conflict (key) do nothing;
