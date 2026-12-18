! main.f90 -- Eigen Fortran CLI.
!   eigen <op> <a> [b]        op in add/sub/mul/transpose/det/inverse
!   eigen scale <scalar> <a>
! Matrices use the literal format "1,2;3,4" (rows ';', entries ',').
! Errors print "error: <message>" to stderr and exit 1; usage exit 2.
program eigen_cli
  use eigen
  implicit none

  character(len=:), allocatable :: op, arg2, arg3, outstr
  real(dp), allocatable :: a(:,:), b(:,:), res(:,:)
  real(dp) :: scalar, detval
  integer :: stat, nargs

  nargs = command_argument_count()
  if (nargs < 2) then
    call usage()
    call exit(2)
  end if
  call get_arg(1, op)
  call get_arg(2, arg2)

  select case (trim(op))
  case ("add", "sub", "mul")
    if (nargs /= 3) then
      call usage()
    call exit(2)
    end if
    call get_arg(3, arg3)
    call parse_literal(trim(arg2), a, stat)
    if (stat /= EIGEN_OK) call fail(stat)
    call parse_literal(trim(arg3), b, stat)
    if (stat /= EIGEN_OK) call fail(stat)
    select case (trim(op))
    case ("add")
      call mat_add(a, b, res, stat)
    case ("sub")
      call mat_sub(a, b, res, stat)
    case default
      call mat_mul(a, b, res, stat)
    end select
    if (stat /= EIGEN_OK) call fail(stat)
    call format_matrix(res, outstr)
    print '(A)', trim(outstr)
  case ("scale")
    if (nargs /= 3) then
      call usage()
    call exit(2)
    end if
    call get_arg(3, arg3)
    call parse_number_token(trim(arg2), scalar, stat)
    if (stat /= EIGEN_OK) then
      write(0, '(A)') "error: bad scalar '" // trim(arg2) // "'"
    call exit(2)
    end if
    call parse_literal(trim(arg3), a, stat)
    if (stat /= EIGEN_OK) call fail(stat)
    call mat_scale(a, scalar, res, stat)
    if (stat /= EIGEN_OK) call fail(stat)
    call format_matrix(res, outstr)
    print '(A)', trim(outstr)
  case ("transpose", "inverse")
    if (nargs /= 2) then
      call usage()
    call exit(2)
    end if
    call parse_literal(trim(arg2), a, stat)
    if (stat /= EIGEN_OK) call fail(stat)
    if (trim(op) == "transpose") then
      call mat_transpose(a, res, stat)
    else
      call mat_inverse(a, res, stat)
    end if
    if (stat /= EIGEN_OK) call fail(stat)
    call format_matrix(res, outstr)
    print '(A)', trim(outstr)
  case ("det")
    if (nargs /= 2) then
      call usage()
    call exit(2)
    end if
    call parse_literal(trim(arg2), a, stat)
    if (stat /= EIGEN_OK) call fail(stat)
    call mat_det(a, detval, stat)
    if (stat /= EIGEN_OK) call fail(stat)
    block
      character(len=:), allocatable :: ds
      call format_number(detval, ds)
      print '(A)', trim(ds)
    end block
  case default
    write(0, '(A)') "error: unknown op '" // trim(op) // "'"
    call usage()
    call exit(2)
  end select

contains

  subroutine get_arg(i, s)
    integer, intent(in) :: i
    character(len=:), allocatable, intent(out) :: s
    integer :: ln
    call get_command_argument(i, length=ln)
    allocate(character(len=ln) :: s)
    call get_command_argument(i, s)
  end subroutine get_arg

  subroutine fail(stat)
    integer, intent(in) :: stat
    write(0, '(A)') "error: " // trim(status_message(stat))
    call exit(1)
  end subroutine fail

  subroutine usage()
    write(0, '(A)') "usage: eigen <add|sub|mul|transpose|det|inverse> <a> [b]"
    write(0, '(A)') "       eigen scale <scalar> <a>"
    write(0, '(A)') "matrices look like ""1,2;3,4"""
  end subroutine usage

end program eigen_cli
