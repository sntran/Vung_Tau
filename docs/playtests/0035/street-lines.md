# The street lines of plan 0032, Q9 to Q14: the sheets

2026-12-22, branch `fix/0032-street-lines`. Each sheet has `main` (`66acff90`) at the top and the branch below, at 09:30, on Low, with `look=data` and the traffic. The eye is 1.6 m over the ground. At the junctions there is also a view from 32 m up. I looked at each sheet and wrote what I see that is wrong.

## The junctions

### Ba Cu and Lê Lai

![Ba Cu and Lê Lai](lines_ba_cu_le_lai.jpg)

The strip of sidewalk across Ba Cu is out (D-0035-08), and the brown box on the asphalt is out (Q9).

Wrong: the side walls of the corner houses are blank grey walls with no windows (on `main` also).

### Ba Cu and Trần Hưng Đạo

![Ba Cu and Trần Hưng Đạo](lines_ba_cu_tran_hung_dao.jpg)

The strip across the street and the blue box on the asphalt are out.

Wrong: on the left sidewalk of Ba Cu a piece of ground of about 1 m by 3 m comes through the sidewalk (seen from above). Between the sidewalk of Trần Hưng Đạo and the houses there is a strip of bare ground (on `main` also).

### Ba Cu and Lê Lợi

![Ba Cu and Lê Lợi](lines_ba_cu_le_loi.jpg)

The ground on the asphalt is out (D-0009-29).

Wrong: the sidewalks of Lê Lợi have gaps of asphalt, 2 m to 3 m wide. The map has a footway across the street there, and a sidewalk stops at it. The game draws no zebra crossing at these places (on `main` also).

### Trương Công Định and Quang Trung

![Trương Công Định and Quang Trung](lines_truong_cong_dinh_quang_trung.jpg)

The asphalt where the median of Quang Trung ends was black, with ground in it, on `main` also. It is asphalt now (`Showcase.median_end_faces()`).

Wrong: two small pieces of sidewalk, about 1 m by 2 m, lie between the two carriageways. They are the sidewalk of the 14 m of Trương Công Định between the carriageways (the way 1423071605). The median of Hạ Long is a strip of ground with no curb (on `main` also). The corner on the left is empty now: the houses of World that stood before Cảng vụ are out, because the photo of 2019 shows no house there.

### Trương Công Định and Trần Hưng Đạo

![Trương Công Định and Trần Hưng Đạo](lines_truong_cong_dinh_tran_hung_dao.jpg)

The row of parked motorbikes across the street and the pieces of ground on the asphalt are out.

Wrong: the houses are plain boxes, with bare ground between them and the sidewalk. This part has no lots of the data (on `main` also).

## The streets

### Ba Cu (Q9)

![Ba Cu](lines_ba_cu.jpg)

The line of the street is in the middle of the asphalt, with trees, poles, and shop fronts on the two sides. I see nothing wrong.

### Trần Phú (Q10)

![Trần Phú](lines_tran_phu.jpg)

The asphalt is 12 m wide. Wrong: the houses are plain boxes (on `main` also).

### Trương Công Định (Q11)

![Trương Công Định](lines_truong_cong_dinh.jpg)

The asphalt is 12 m wide, and the line is 4 m to the middle. Wrong: the houses are plain boxes on bare ground, and the sidewalk on the right is very narrow at the grey box ([narrow-sidewalks.md](narrow-sidewalks.md)).

### Thống Nhất (Q12)

![Thống Nhất](lines_thong_nhat.jpg)

The old part is one street with two directions. The strip of ground in the middle and the scooter on the sidewalk are out. I see nothing wrong.

![The part of Thống Nhất after January 2019](lines_thong_nhat_after_2019.jpg)

The part that opened after January 2019 is out: the ground, the trees, and the bushes are there now. I see nothing wrong.

### Lê Lai (Q13)

![Lê Lai, the first half](lines_le_lai.jpg)

The first half has 6 m of asphalt. Wrong: the sidewalk on the left is narrow, and the sidewalk on the right ends with a square corner, not a round one.

![Lê Lai, the second half](lines_le_lai_second_half.jpg)

The second half has 8 m of asphalt. I see nothing wrong.
