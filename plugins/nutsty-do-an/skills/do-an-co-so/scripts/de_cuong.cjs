// Dựng đề cương đồ án cơ sở (.docx). Cần gói npm "docx": npm install docx
// node de_cuong.cjs [thư mục đồ án, mặc định <repo>/docs/do-an-co-so]
const fs=require('fs'),path=require('path'),cp=require('child_process');
let docxLib;try{docxLib=docxLib;}catch(e){console.error('Thiếu gói "docx". Chạy: npm install docx (trong thư mục này hoặc thư mục cha).');process.exit(1);}
const ROOT=(()=>{try{return cp.execSync('git rev-parse --show-toplevel').toString().trim();}catch(e){return process.cwd();}})();
const DIR=process.argv[2]||path.join(ROOT,'docs','do-an-co-so');
const INFO=JSON.parse(fs.readFileSync(path.join(DIR,'thong-tin.json'),'utf8'));
const PLAN=JSON.parse(fs.readFileSync(path.join(__dirname,'..','references','ke-hoach-12-tuan.json'),'utf8'));
const {ImageRun,TabStopType,PageBorderDisplay,PageBorderOffsetFrom,Document,Packer,Paragraph,TextRun,Table,TableRow,TableCell,WidthType,ShadingType,AlignmentType,LevelFormat,BorderStyle}=require('docx');
const F="Times New Roman", S=26;
const p=(t,o={})=>new Paragraph({spacing:{after:80,line:300},alignment:o.align,indent:o.indent,children:[].concat(t).map(x=>typeof x==='string'?new TextRun({text:x,font:F,size:S,bold:o.bold,italics:o.it}):x)});
const b=(t,o={})=>new TextRun({text:t,font:F,size:S,bold:true,...o});
const h=(t)=>new Paragraph({spacing:{before:200,after:100},keepNext:true,children:[b(t)]});
const li=(t,lvl=0)=>new Paragraph({numbering:{reference:'bul',level:lvl},spacing:{after:40,line:300},children:[].concat(t).map(x=>typeof x==='string'?new TextRun({text:x,font:F,size:S}):x)});
const border={style:BorderStyle.SINGLE,size:4,color:"808080"};const borders={top:border,bottom:border,left:border,right:border};
const W=[1000,4626,3400];
const cell=(t,i,hd)=>new TableCell({width:{size:W[i],type:WidthType.DXA},borders,margins:{top:60,bottom:60,left:100,right:100},shading:hd?{type:ShadingType.CLEAR,fill:"E7E6E6"}:undefined,children:[new Paragraph({alignment:i==0?AlignmentType.CENTER:undefined,children:[new TextRun({text:t,font:F,size:24,bold:hd})]})]});
const weeks=PLAN.tuan.map(w=>[String(w.tuan),w.noi_dung,w.ket_qua]);
const table=new Table({width:{size:9026,type:WidthType.DXA},columnWidths:W,rows:[new TableRow({tableHeader:true,children:["Tuần","Nội dung công việc","Kết quả cần đạt"].map((t,i)=>cell(t,i,true))}),...weeks.map(r=>new TableRow({children:r.map((t,i)=>cell(t,i))}))]});
const kids=[
new Paragraph({alignment:AlignmentType.CENTER,spacing:{after:240},children:[b("ĐỀ CƯƠNG ĐỒ ÁN CƠ SỞ",{size:32})]}),
p("Họ và tên sinh viên: "+INFO.sinh_vien),
p("Mã số sinh viên: "+INFO.mssv),
p("Lớp: "+INFO.lop),
h("1. TÊN ĐỀ TÀI:"),
p("Xây dựng trình phát nhạc đa nền tảng Nutsty với giao diện màu thích ứng và lời bài hát đồng bộ thời gian thực",{indent:{left:360}}),
h("2. MỤC TIÊU"),
p(b("2.1. Mục tiêu tổng quát")),
p("Xây dựng một ứng dụng nghe nhạc chạy trên máy tính (Linux và Windows), phát được nhạc trên máy và nhạc trực tuyến, có giao diện tự đổi màu theo ảnh bìa và hình nền, hiển thị lời bài hát đồng bộ; qua đó nghiên cứu, cài đặt và đánh giá các kỹ thuật xử lý âm thanh, xử lý màu sắc và đồng bộ thời gian được sử dụng."),
p(b("2.2. Mục tiêu cụ thể")),
li("Tìm hiểu và triển khai:"),
li("Kiến trúc tách giao diện (Qt 6 / QML) và tiến trình nền phát nhạc (Python + mpv) giao tiếp qua IPC",1),
li("Phát nhạc liền mạch (gapless), chuyển bài mượt (crossfade), bộ cân bằng âm (equalizer)",1),
li("Trích xuất bảng màu chủ đạo bằng phân cụm K-means trong không gian màu OKLAB/OKLCH",1),
li("Đồng bộ lời bài hát theo dòng và theo từng chữ (định dạng LRC)",1),
li("Đồng bộ trạng thái nghe giữa nhiều máy qua máy chủ Cloudflare Workers + D1 (Nghe Cùng)",1),
li("Đo đạc và đánh giá:"),
li("Thời gian trích màu, độ lệch màu và độ tương phản của bảng màu",1),
li("Độ trễ chuyển bài, thời gian khởi động, mức dùng CPU và RAM",1),
li("Độ lệch thời gian khi Nghe Cùng giữa hai máy",1),
li("So sánh kết quả giữa các thuật toán và giữa hai hệ điều hành."),
h("3. CHỨC NĂNG HỆ THỐNG"),
p(b("(1) Quản lý thư viện nhạc")),
li("Quét nhạc trên máy (flac, m4a, opus, mp3), tìm kiếm bài hát"),
li("Tạo, sửa, xóa danh sách phát; nhập danh sách phát từ Spotify"),
p(b("(2) Phát nhạc")),
li("Phát, tạm dừng, chuyển bài, tua, hàng đợi, phát ngẫu nhiên"),
li("Phát liền mạch, chuyển bài mượt, bộ cân bằng âm"),
li("Phát và tải nhạc từ nguồn trực tuyến"),
p(b("(3) Giao diện màu thích ứng")),
li("Trích màu chủ đạo từ ảnh bìa và hình nền, cập nhật giao diện theo thời gian thực"),
p(b("(4) Lời bài hát")),
li("Tìm lời bài hát từ nhiều nguồn, hiển thị đồng bộ theo dòng và theo từng chữ trong ứng dụng"),
li("Chỉnh độ lệch thời gian của lời khi lời chạy nhanh hoặc chậm hơn nhạc"),
p(b("(5) Nghe Cùng và kết bạn")),
li("Kết bạn, xem bạn bè đang nghe gì, nghe cùng nhau giữa Linux và Windows"),
p(b("(6) Lời bài hát trên desktop")),
li("Hiển thị lời bài hát nổi trực tiếp trên màn hình desktop, đồng bộ theo bài đang phát"),
li("11 mẫu hiển thị: Điện ảnh Serif, Apple Music, Tối giản lướt, Đồ họa chuyển động, Biểu cảm Mochy, Biến hóa chuyển động, Sân khấu chữ, Sân khấu chữ tối đa, Xếp tầng, Phối cảnh, Gợn nước"),
li("Màu chữ tự lấy theo hình nền và ảnh bìa; xem trước từng mẫu trước khi chọn"),
h("4. SẢN PHẨM ĐẦU RA"),
p(b("4.1. Phần mềm")),
li("Ứng dụng Nutsty viết bằng Python và Qt 6 / QML:"),
li("Bản chạy trên Linux (Wayland) và bản cài đặt trên Windows",1),
li("Đầy đủ các chức năng ở mục 3",1),
li("Công cụ thực nghiệm đo hiệu năng và so sánh thuật toán trích màu"),
p(b("4.2. Báo cáo")),
li("40–60 trang gồm:"),
li("Chương 1: Tổng quan đề tài",1),
li("Chương 2: Cơ sở lý thuyết",1),
li("Chương 3: Phân tích và thiết kế hệ thống",1),
li("Chương 4: Cài đặt và kết quả thực nghiệm",1),
li("Chương 5: Kết luận và hướng phát triển",1),
p(b("4.3. Demo")),
li("Video demo (5–10 phút) trên cả Linux và Windows"),
h("5. KẾ HOẠCH THỰC HIỆN"),
table,
];
const LOGO=fs.readFileSync(path.join(DIR,INFO.logo||'logo-vnuk.png'));
const c=(t,o={})=>new Paragraph({alignment:AlignmentType.CENTER,spacing:{before:o.before||0,after:o.after||0,line:o.line||276},children:[new TextRun({text:t,font:F,size:o.size||S,bold:o.bold})]});
const info=(k,v)=>new Paragraph({tabStops:[{type:TabStopType.LEFT,position:4400}],indent:{left:1300},spacing:{after:100},children:[new TextRun({text:k,font:F,size:S}),new TextRun({text:"\t: "+v,font:F,size:S,bold:true})]});
const cover=[
new Paragraph({alignment:AlignmentType.CENTER,spacing:{before:120,after:0},children:[new ImageRun({type:'png',data:LOGO,transformation:{width:560,height:Math.round(560*260/2676)}})]}),
c("CHƯƠNG TRÌNH "+INFO.chuong_trinh.toUpperCase(),{before:360,bold:true}),
c("────────────────",{before:60}),
c("ĐỀ CƯƠNG",{before:1200,size:36,bold:true}),
c("ĐỒ ÁN CƠ SỞ",{before:60,size:36,bold:true}),
c("ĐỀ TÀI:",{before:900,size:26,bold:true}),
c("XÂY DỰNG TRÌNH PHÁT NHẠC ĐA NỀN TẢNG NUTSTY",{before:120,size:30,bold:true,line:320}),
c("VỚI GIAO DIỆN MÀU THÍCH ỨNG",{size:30,bold:true,line:320}),
c("VÀ LỜI BÀI HÁT ĐỒNG BỘ THỜI GIAN THỰC",{size:30,bold:true,line:320,after:1300}),
info("Giảng viên hướng dẫn",INFO.gvhd),
info("Sinh viên thực hiện",INFO.sinh_vien),
info("Mã số sinh viên",INFO.mssv),
info("Lớp",INFO.lop),
c("Đà Nẵng, tháng 12 năm 2026",{before:1200,bold:true}),
];
const doc=new Document({numbering:{config:[{reference:'bul',levels:[{level:0,format:LevelFormat.BULLET,text:"•",alignment:AlignmentType.LEFT,style:{paragraph:{indent:{left:720,hanging:360}}}},{level:1,format:LevelFormat.BULLET,text:"–",alignment:AlignmentType.LEFT,style:{paragraph:{indent:{left:1440,hanging:360}}}}]}]},
styles:{default:{document:{run:{font:F,size:S}}}},
sections:[{properties:{page:{size:{width:11906,height:16838},margin:{top:1200,right:1200,bottom:1200,left:1440},borders:{pageBorders:{display:"allPages",offsetFrom:PageBorderOffsetFrom.TEXT},pageBorderTop:{style:BorderStyle.DOUBLE,size:12,color:"1F3060",space:24},pageBorderBottom:{style:BorderStyle.DOUBLE,size:12,color:"1F3060",space:24},pageBorderLeft:{style:BorderStyle.DOUBLE,size:12,color:"1F3060",space:24},pageBorderRight:{style:BorderStyle.DOUBLE,size:12,color:"1F3060",space:24}}}},children:cover},{properties:{page:{size:{width:11906,height:16838},margin:{top:1440,right:1440,bottom:1440,left:1440}}},children:kids}]});
const OUT=path.join(DIR,'de-cuong-nutsty.docx');
Packer.toBuffer(doc).then(buf=>{fs.writeFileSync(OUT,buf);console.log(OUT);});
