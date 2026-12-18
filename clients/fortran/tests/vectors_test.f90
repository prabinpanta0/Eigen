! vectors_test.f90 -- runs the shared vectors in tests/vectors.txt
! against the Fortran eigen module (in-process; operations report
! status codes, so error cases need no child process).
!
! Usage: vectors_test [path-to-vectors.txt]
! Prints one "ok <name>" / "FAIL <name>" line per case plus SUMMARY;
! exits 1 if any case fails.
program vectors_test
  use eigen
  implicit none

  character(len=:), allocatable :: ptok(:)
  integer :: ppos

  character(len=:), allocatable :: path
  integer :: passed, failed, ios, unit
  character(len=4096) :: line
  character(len=:), allocatable :: text

  if (command_argument_count() >= 1) then
    block
      integer :: ln
      call get_command_argument(1, length=ln)
      allocate(character(len=ln) :: path)
      call get_command_argument(1, path)
    end block
  else
    path = "tests/vectors.txt"
  end if

  allocate(character(len=0) :: text)
  open(newunit=unit, file=path, status="old", iostat=ios)
  if (ios /= 0) then
    write(0, '(A)') "FAIL vectors: cannot open " // trim(path)
    call exit(1)
  end if
  do
    read(unit, '(A)', iostat=ios) line
    if (ios /= 0) exit
    if (len_trim(line) == 0) cycle
    if (line(1:1) == "#") cycle
    text = text // trim(line) // " "
  end do
  close(unit)

  call tokenize(text)
  ppos = 1
  passed = 0
  failed = 0
  do while (ppos <= size(ptok))
    call run_one(passed, failed)
  end do
  write(*, '(A,I0,A,I0,A,I0)') "SUMMARY total=", passed + failed, &
      " pass=", passed, " fail=", failed
  if (failed > 0) call exit(1)

contains

  subroutine tokenize(s)
    character(len=*), intent(in) :: s
    character(len=:), allocatable :: cur, toks(:)
    integer :: i, n, count2
    ! First pass: count tokens.
    count2 = 0
    block
      logical :: in_tok
      in_tok = .false.
      do i = 1, len(s)
        if (s(i:i) == " " .or. s(i:i) == achar(9) .or. &
            s(i:i) == achar(13) .or. s(i:i) == achar(10)) then
          in_tok = .false.
        else if (.not. in_tok) then
          count2 = count2 + 1
          in_tok = .true.
        end if
      end do
    end block
    allocate(character(len=len(s)) :: toks(max(1, count2)))
    toks = ""
    block
      integer :: ti
      logical :: in_tok
      ti = 0
      in_tok = .false.
      cur = ""
      do i = 1, len(s)
        if (s(i:i) == " " .or. s(i:i) == achar(9) .or. &
            s(i:i) == achar(13) .or. s(i:i) == achar(10)) then
          if (in_tok) then
            ti = ti + 1
            toks(ti) = trim(cur)
            cur = ""
            in_tok = .false.
          end if
        else
          cur = cur // s(i:i)
          in_tok = .true.
        end if
      end do
      if (in_tok) then
        ti = ti + 1
        toks(ti) = trim(cur)
      end if
      n = ti
    end block
    allocate(character(len=len(toks(1))) :: ptok(n))
    ptok = toks(1:n)
  end subroutine tokenize

  function peek() result(tok)
    character(len=:), allocatable :: tok
    tok = ptok(ppos)
  end function peek

  function next_tok() result(tok)
    character(len=:), allocatable :: tok
    tok = ptok(ppos)
    ppos = ppos + 1
  end function next_tok

  subroutine read_mat(mat, stat)
    real(dp), allocatable, intent(out) :: mat(:,:)
    integer, intent(out) :: stat
    integer :: r, c, i, j, ios
    real(dp) :: v
    read(ptok(ppos), *) r; ppos = ppos + 1
    read(ptok(ppos), *) c; ppos = ppos + 1
    allocate(mat(r, c))
    do i = 1, r
      do j = 1, c
        read(ptok(ppos), *, iostat=ios) v
        ppos = ppos + 1
        if (ios /= 0) then
          stat = EIGEN_ERR_BADARG
          return
        end if
        mat(i,j) = v
      end do
    end do
    stat = EIGEN_OK
  end subroutine read_mat

  subroutine run_one(passed, failed)
    integer, intent(inout) :: passed, failed
    character(len=:), allocatable :: kw, name, op, status, tok
    real(dp), allocatable :: a(:,:), b(:,:), res(:,:), expect(:,:)
    real(dp) :: tol, scalar, detval, maxdiff
    integer :: stat, i, j, eqpos
    logical :: is_error, ok

    kw = next_tok()
    name = next_tok()
    op = next_tok()
    status = next_tok()
    tol = 1.0d-9
    scalar = 0.0_dp
    do while (ppos <= size(ptok) .and. index(peek(), "=") > 0)
      tok = next_tok()
      eqpos = index(tok, "=")
      if (tok(1:eqpos-1) == "tol") then
        read(tok(eqpos+1:), *) tol
      else if (tok(1:eqpos-1) == "scalar") then
        read(tok(eqpos+1:), *) scalar
      else
        write(*, '(A,A)') "FAIL ", trim(name) // ": unknown option " // trim(tok)
        failed = failed + 1
        return
      end if
    end do

    tok = next_tok()  ! "a"
    if (trim(tok) /= "a") then
      write(*, '(A,A)') "FAIL ", trim(name) // ": expected 'a', got " // trim(tok)
      failed = failed + 1
      return
    end if
    call read_mat(a, stat)
    if (trim(op) == "add" .or. trim(op) == "sub" .or. trim(op) == "mul") then
      tok = next_tok()  ! "b"
      call read_mat(b, stat)
    end if
    is_error = trim(status) == "error"
    if (.not. is_error) then
      tok = next_tok()  ! "expect"
      call read_mat(expect, stat)
    end if
    tok = next_tok()  ! "end"

    select case (trim(op))
    case ("add")
      call mat_add(a, b, res, stat)
    case ("sub")
      call mat_sub(a, b, res, stat)
    case ("mul")
      call mat_mul(a, b, res, stat)
    case ("scale")
      call mat_scale(a, scalar, res, stat)
    case ("transpose")
      call mat_transpose(a, res, stat)
    case ("det")
      call mat_det(a, detval, stat)
      if (stat == EIGEN_OK) then
        allocate(res(1,1))
        res(1,1) = detval
      end if
    case ("inverse")
      call mat_inverse(a, res, stat)
    case default
      stat = EIGEN_ERR_BADARG
    end select

    if (is_error) then
      ok = stat /= EIGEN_OK
    else
      ok = stat == EIGEN_OK
      if (ok) then
        if (size(res,1) /= size(expect,1) .or. size(res,2) /= size(expect,2)) then
          ok = .false.
        else
          maxdiff = 0.0_dp
          do j = 1, size(res,2)
            do i = 1, size(res,1)
              if (.not. (abs(res(i,j) - expect(i,j)) <= tol)) ok = .false.
              maxdiff = max(maxdiff, abs(res(i,j) - expect(i,j)))
            end do
          end do
        end if
      end if
    end if

    if (ok) then
      write(*, '(A,A)') "ok ", trim(name)
      passed = passed + 1
    else
      write(*, '(A,A)') "FAIL ", trim(name)
      failed = failed + 1
    end if
  end subroutine run_one

end program vectors_test
