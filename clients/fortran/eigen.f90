! eigen.f90 -- Fortran matrix library for the Eigen polyglot gathering.
!
! Matrices are 2-D real(dp) arrays. Every operation reports a status
! code instead of trapping (matching the C++ engine's codes):
!   EIGEN_OK = 0, EIGEN_ERR_DIM = 1, EIGEN_ERR_BADARG = 2,
!   EIGEN_ERR_SINGULAR = 3
! Dimension mismatches, non-square det/inverse, singular inverses and
! non-finite inputs/results are all reported, never crashed on.
!
! Singularity is scale-aware (the cross-client contract): a pivot at
! or below 1e-12 * max|entry| of the input counts as zero, so [1e-13]
! inverts correctly while scaled-up singular matrices are rejected.
!
! Literal format: rows separated by ';', entries by ',' ("1,2;3,4").
module eigen
  use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
  implicit none
  private

  integer, parameter, public :: dp = kind(1.0d0)
  integer, parameter, public :: EIGEN_OK = 0
  integer, parameter, public :: EIGEN_ERR_DIM = 1
  integer, parameter, public :: EIGEN_ERR_BADARG = 2
  integer, parameter, public :: EIGEN_ERR_SINGULAR = 3

  real(dp), parameter :: PIVOT_REL_TOL = 1.0d-12

  public :: mat_add, mat_sub, mat_mul, mat_scale, mat_transpose
  public :: mat_det, mat_inverse
  public :: parse_literal, parse_number_token, format_matrix, format_number
  public :: status_message

contains

  function status_message(stat) result(msg)
    integer, intent(in) :: stat
    character(len=:), allocatable :: msg
    select case (stat)
    case (EIGEN_OK)
      msg = "ok"
    case (EIGEN_ERR_DIM)
      msg = "dimension mismatch"
    case (EIGEN_ERR_BADARG)
      msg = "invalid argument"
    case (EIGEN_ERR_SINGULAR)
      msg = "singular matrix"
    case default
      msg = "unknown error"
    end select
  end function status_message

  subroutine check_finite(mat, stat)
    real(dp), intent(in) :: mat(:,:)
    integer, intent(out) :: stat
    integer :: i, j
    stat = EIGEN_OK
    do j = 1, size(mat, 2)
      do i = 1, size(mat, 1)
        if (.not. ieee_is_finite(mat(i,j))) then
          stat = EIGEN_ERR_BADARG
          return
        end if
      end do
    end do
  end subroutine check_finite

  subroutine mat_add(a, b, res, stat)
    real(dp), intent(in) :: a(:,:), b(:,:)
    real(dp), allocatable, intent(out) :: res(:,:)
    integer, intent(out) :: stat
    call check_finite(a, stat)
    if (stat /= EIGEN_OK) return
    call check_finite(b, stat)
    if (stat /= EIGEN_OK) return
    if (size(a,1) /= size(b,1) .or. size(a,2) /= size(b,2)) then
      stat = EIGEN_ERR_DIM
      return
    end if
    allocate(res(size(a,1), size(a,2)))
    res = a + b
    call check_finite(res, stat)
  end subroutine mat_add

  subroutine mat_sub(a, b, res, stat)
    real(dp), intent(in) :: a(:,:), b(:,:)
    real(dp), allocatable, intent(out) :: res(:,:)
    integer, intent(out) :: stat
    call check_finite(a, stat)
    if (stat /= EIGEN_OK) return
    call check_finite(b, stat)
    if (stat /= EIGEN_OK) return
    if (size(a,1) /= size(b,1) .or. size(a,2) /= size(b,2)) then
      stat = EIGEN_ERR_DIM
      return
    end if
    allocate(res(size(a,1), size(a,2)))
    res = a - b
    call check_finite(res, stat)
  end subroutine mat_sub

  subroutine mat_mul(a, b, res, stat)
    real(dp), intent(in) :: a(:,:), b(:,:)
    real(dp), allocatable, intent(out) :: res(:,:)
    integer, intent(out) :: stat
    integer :: i, j, k
    real(dp) :: acc
    call check_finite(a, stat)
    if (stat /= EIGEN_OK) return
    call check_finite(b, stat)
    if (stat /= EIGEN_OK) return
    if (size(a,2) /= size(b,1)) then
      stat = EIGEN_ERR_DIM
      return
    end if
    allocate(res(size(a,1), size(b,2)))
    do j = 1, size(b,2)
      do i = 1, size(a,1)
        acc = 0.0_dp
        do k = 1, size(a,2)
          acc = acc + a(i,k) * b(k,j)
        end do
        res(i,j) = acc
      end do
    end do
    call check_finite(res, stat)
  end subroutine mat_mul

  subroutine mat_scale(mat, scalar, res, stat)
    real(dp), intent(in) :: mat(:,:), scalar
    real(dp), allocatable, intent(out) :: res(:,:)
    integer, intent(out) :: stat
    if (.not. ieee_is_finite(scalar)) then
      stat = EIGEN_ERR_BADARG
      return
    end if
    call check_finite(mat, stat)
    if (stat /= EIGEN_OK) return
    allocate(res(size(mat,1), size(mat,2)))
    res = mat * scalar
    call check_finite(res, stat)
  end subroutine mat_scale

  subroutine mat_transpose(mat, res, stat)
    real(dp), intent(in) :: mat(:,:)
    real(dp), allocatable, intent(out) :: res(:,:)
    integer, intent(out) :: stat
    integer :: i, j
    call check_finite(mat, stat)
    if (stat /= EIGEN_OK) return
    allocate(res(size(mat,2), size(mat,1)))
    do j = 1, size(mat,2)
      do i = 1, size(mat,1)
        res(j,i) = mat(i,j)
      end do
    end do
    stat = EIGEN_OK
  end subroutine mat_transpose

  function pivot_eps(mat) result(eps)
    real(dp), intent(in) :: mat(:,:)
    real(dp) :: eps
    eps = PIVOT_REL_TOL * maxval(abs(mat))
  end function pivot_eps

  subroutine mat_det(mat, val, stat)
    real(dp), intent(in) :: mat(:,:)
    real(dp), intent(out) :: val
    integer, intent(out) :: stat
    real(dp), allocatable :: w(:,:)
    real(dp) :: eps, best, piv, factor, tmp
    integer :: n, i, j, k, pbest
    call check_finite(mat, stat)
    if (stat /= EIGEN_OK) return
    if (size(mat,1) /= size(mat,2)) then
      stat = EIGEN_ERR_DIM
      return
    end if
    n = size(mat,1)
    allocate(w(n,n))
    w = mat
    eps = pivot_eps(mat)
    val = 1.0_dp
    do k = 1, n
      pbest = k
      best = abs(w(k,k))
      do i = k+1, n
        if (abs(w(i,k)) > best) then
          best = abs(w(i,k))
          pbest = i
        end if
      end do
      if (best <= eps) then
        val = 0.0_dp
        stat = EIGEN_OK
        return
      end if
      if (pbest /= k) then
        do j = 1, n
          tmp = w(k,j); w(k,j) = w(pbest,j); w(pbest,j) = tmp
        end do
        val = -val
      end if
      piv = w(k,k)
      val = val * piv
      do i = k+1, n
        factor = w(i,k) / piv
        if (factor /= 0.0_dp) then
          do j = k, n
            w(i,j) = w(i,j) - factor * w(k,j)
          end do
        end if
      end do
    end do
    stat = EIGEN_OK
  end subroutine mat_det

  subroutine mat_inverse(mat, res, stat)
    real(dp), intent(in) :: mat(:,:)
    real(dp), allocatable, intent(out) :: res(:,:)
    integer, intent(out) :: stat
    real(dp), allocatable :: aug(:,:)
    real(dp) :: eps, best, piv, factor, tmp
    integer :: n, i, j, k, pbest, width
    call check_finite(mat, stat)
    if (stat /= EIGEN_OK) return
    if (size(mat,1) /= size(mat,2)) then
      stat = EIGEN_ERR_DIM
      return
    end if
    n = size(mat,1)
    width = 2*n
    allocate(aug(n,width))
    aug = 0.0_dp
    do i = 1, n
      aug(i,1:n) = mat(i,:)
      aug(i,n+i) = 1.0_dp
    end do
    eps = pivot_eps(mat)
    do k = 1, n
      pbest = k
      best = abs(aug(k,k))
      do i = k+1, n
        if (abs(aug(i,k)) > best) then
          best = abs(aug(i,k))
          pbest = i
        end if
      end do
      if (best <= eps) then
        stat = EIGEN_ERR_SINGULAR
        return
      end if
      if (pbest /= k) then
        do j = 1, width
          tmp = aug(k,j); aug(k,j) = aug(pbest,j); aug(pbest,j) = tmp
        end do
      end if
      piv = aug(k,k)
      aug(k,:) = aug(k,:) / piv
      do i = 1, n
        if (i /= k) then
          factor = aug(i,k)
          if (factor /= 0.0_dp) then
            aug(i,:) = aug(i,:) - factor * aug(k,:)
          end if
        end if
      end do
    end do
    allocate(res(n,n))
    res = aug(:, n+1:width)
    call check_finite(res, stat)
  end subroutine mat_inverse

  ! Split str on every occurrence of single-character sep.
  subroutine split_on(str, sep, parts)
    character(len=*), intent(in) :: str
    character(len=1), intent(in) :: sep
    character(len=:), allocatable, intent(out) :: parts(:)
    integer :: n, i, start, count2
    n = len_trim(str)
    count2 = 1
    do i = 1, n
      if (str(i:i) == sep) count2 = count2 + 1
    end do
    allocate(character(len=n) :: parts(count2))
    parts = ""
    start = 1
    count2 = 1
    do i = 1, n
      if (str(i:i) == sep) then
        if (i > start) parts(count2) = adjustl(str(start:i-1))
        ! track trimmed length via assignment; empty pieces stay ""
        parts(count2) = trim(adjustl(str(start:i-1)))
        count2 = count2 + 1
        start = i + 1
      end if
    end do
    if (start <= n) then
      parts(count2) = trim(adjustl(str(start:n)))
    else if (start == n+1) then
      parts(count2) = ""
    end if
    ! Shrink each part to its trimmed length by reallocation copy.
    do i = 1, size(parts)
      parts(i) = trim(parts(i))
    end do
  end subroutine split_on

  subroutine parse_number_token(token, val, stat)
    character(len=*), intent(in) :: token
    real(dp), intent(out) :: val
    integer, intent(out) :: stat
    integer :: ios
    character(len=:), allocatable :: t
    t = trim(adjustl(token))
    if (len(t) == 0) then
      stat = EIGEN_ERR_BADARG
      val = 0.0_dp
      return
    end if
    read(t, *, iostat=ios) val
    if (ios /= 0) then
      stat = EIGEN_ERR_BADARG
      val = 0.0_dp
      return
    end if
    if (.not. ieee_is_finite(val)) then
      stat = EIGEN_ERR_BADARG
      return
    end if
    stat = EIGEN_OK
  end subroutine parse_number_token

  subroutine parse_literal(str, mat, stat)
    character(len=*), intent(in) :: str
    real(dp), allocatable, intent(out) :: mat(:,:)
    integer, intent(out) :: stat
    character(len=:), allocatable :: row_strs(:), cell_strs(:)
    real(dp), allocatable :: rows_data(:,:)
    integer :: nrows, ncols, i, j, ios
    real(dp) :: v
    call split_on(str, ';', row_strs)
    nrows = size(row_strs)
    if (nrows == 0) then
      stat = EIGEN_ERR_BADARG
      return
    end if
    ! First row determines cols; validate all rows same length.
    call split_on(row_strs(1), ',', cell_strs)
    ncols = size(cell_strs)
    if (nrows == 0 .or. ncols == 0) then
      stat = EIGEN_ERR_BADARG
      return
    end if
    allocate(rows_data(nrows, ncols))
    do i = 1, nrows
      call split_on(row_strs(i), ',', cell_strs)
      if (size(cell_strs) /= ncols) then
        stat = EIGEN_ERR_DIM
        return
      end if
      do j = 1, ncols
        read(cell_strs(j), *, iostat=ios) v
        if (ios /= 0 .or. .not. ieee_is_finite(v)) then
          stat = EIGEN_ERR_BADARG
          return
        end if
        rows_data(i,j) = v
      end do
    end do
    allocate(mat(nrows, ncols))
    mat = rows_data
    stat = EIGEN_OK
  end subroutine parse_literal

  subroutine format_number(x, s)
    real(dp), intent(in) :: x
    character(len=:), allocatable, intent(out) :: s
    character(len=64) :: buf
    if (x == 0.0_dp) then
      s = "0"
    else if (x == floor(x) .and. abs(x) < 1.0d15) then
      write(buf, '(I0)') int(x, kind=8)
      s = trim(buf)
    else
      write(buf, '(G0.12)') x
      s = trim_trailing_zeros(trim(adjustl(buf)))
    end if
  end subroutine format_number

  ! Trim trailing zeros (and a dangling decimal point) from the
  ! mantissa of a formatted number, preserving any exponent part.
  function trim_trailing_zeros(str) result(out)
    character(len=*), intent(in) :: str
    character(len=:), allocatable :: out
    integer :: epos, dotpos, last, i
    epos = index(str, "e")
    if (epos == 0) epos = index(str, "E")
    if (epos == 0) epos = len_trim(str) + 1
    dotpos = index(str, ".")
    if (dotpos == 0 .or. dotpos > epos) then
      out = str
      return
    end if
    last = epos - 1
    do while (last > dotpos .and. str(last:last) == "0")
      last = last - 1
    end do
    if (last == dotpos) last = dotpos - 1
    out = str(1:last)
    if (epos <= len_trim(str)) out = out // str(epos:len_trim(str))
    i = index(out, ".")
    if (i > 0 .and. i == len(out)) out = out(1:i-1)
  end function trim_trailing_zeros

  subroutine format_matrix(mat, s)
    real(dp), intent(in) :: mat(:,:)
    character(len=:), allocatable, intent(out) :: s
    character(len=:), allocatable :: cell, rowstr
    integer :: i, j
    s = ""
    do i = 1, size(mat,1)
      rowstr = ""
      do j = 1, size(mat,2)
        call format_number(mat(i,j), cell)
        if (j > 1) rowstr = rowstr // "," // cell
        if (j == 1) rowstr = cell
      end do
      if (i > 1) s = s // ";" // rowstr
      if (i == 1) s = rowstr
    end do
  end subroutine format_matrix

end module eigen
