local VERSION = "1.0.0"

local G = getgenv()
local TOKEN = {}
G.EzeAzureToken = TOKEN
if G.EzeAzure and G.EzeAzure.Unload then pcall(G.EzeAzure.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local UIS = game:GetService("UserInputService")
local LP = Players.LocalPlayer
local Cam = workspace.CurrentCamera

local function req(m)
	local ok, r = pcall(require, m)
	pcall(setthreadidentity, 8)
	return ok and r or nil
end
local B = req(RS.client.baseClient)
local P = req(RS.packets)
local AU = req(RS.util.actionUtil)
local TP = req(RS.util.TrajectoryPreview)
if not (B and P and AU and TP) then warn("[Eze Hub] game modules not found") return end

local S = { cfg = {}, conns = {}, hl = {} }
local cfg = S.cfg
G.EzeAzure = S
local function alive() return G.EzeAzure == S and G.EzeAzureToken == TOKEN end

cfg.aimHeight = 4
cfg.aimMargin = 4
cfg.topMargin = 3
cfg.kickCurve = "Auto"
cfg.heightTrim = 0
cfg.kickSpot = "Top Corner"
cfg.cornerSide = "Far Post"
cfg.tackleRange = 12
cfg.parryRange = 14
cfg.parryWindow = 0.5
cfg.speed = 30
cfg.predSkillName = "Auto"

local TEMPLATE_FILE = "azurelatch_templates.json"
local templates = {}
pcall(function() if isfile(TEMPLATE_FILE) then templates = HttpService:JSONDecode(readfile(TEMPLATE_FILE)) end end)
local function saveTemplates() pcall(writefile, TEMPLATE_FILE, HttpService:JSONEncode(templates)) end

local SHOT_DATA = {
	sae = { "skill3", [=[TRJ1|-8000|-54383,301,127243|-1736,-7|44|7qsD2ak83H59BqG_chrCuGvhBhxCmF9hBnoCmDtcr7BsB1VxlCArX5hC5B5Tj9BrDnQztB1DxK1yBvF9J1uBvGpHltB1HnFrwB7JxDplBhCd7oB2DcpiB8CyC7hB6BiEphBK-F7elBuHnbjCgI_ejEqLxb9CkMrakB6MhXWsL5UJoKnbpCwN3SCoJ_RA8IxUVkK7SCqJlRHwIvPB2HtPAyHpOAiHlOAiHtNA0G_IAuEtMAkG_LA-FxKAmFhKAgFvJA2EAAA,
TRJ1|8000|-41412,301,120644|-1736,-60|44|5v5C2qG08mHzuB-b1X5wB6b9W9wByapV_vBwY9SzqBuUhPpoBiS1MntBsS3LlpBkPzInkB4LzF5f-InD_gB8HvBlgBmGQndkEqCjd0CoExbegGnaV4HxV3B6H5WpDmKhX5E-L9WxGsMzRnGyJzShIgKrQrI8IjRlKoJ_P7K2IxNxKqH9O_MkIlO7N0HzM3N6GpLxNkG7L1PuGrLvQkGtKxQ2FpKhSyFxJ_RmF9JtUsFlH9P8DtIjUyEhI_UsEvH9UiE1H_WkEpGzUuDjD1K2B,
TRJ1|5263|-42489,301,120830|-6064,-258|42|540Cy2BkorHp9BylBzlBpzBuelep4BigBxf16BkgBjf18B0fjet2B2a7Y79BkctZ32BoXrU16BgWjS9mBqNrKnwBmO9J3oBwKtGpqB4I9D7oB-FRpa6CevbyB4C1cIyE3bnBsGpZvC0H3e_E2L1WpF4KlZvH2M9TzHmKtT1I8JrTjK8JtT7L8JnShNsJzQrNuIvP_N-HhOlOkHhP_Q4H1M5PuGnNlS4G7L_RiGrL3S6FxK_SsF9M1Z0GhIxRiE9G_PyDzIrVsElDtI2B]=] },
	kaiser = { "skill2", [=[TRJ1|-8000|-54309,301,123885|-1493,-887|44|jusDub8txH7-C-I1Il4CiH9Jz-CmGxMh1CmEnNp1C2CzP5pCY1P9lCX9Q3mCvC3Tt9B5DvT7tBhEnQvzBhGvU_vBjHjVrwBhJjYtnBlJnWllB7HpXvjBmD7YnhBiFlanfsD_b3ayB7a1UAvX_SLnW5EB1FdBfDAFn2BrJ3zC7VPvhB5PI9XhNZ3TpM9BxS1MTnTpMBxS_LVjS3JD5O9IFtNhKDnPzIA_MxIA_MzHAxL3IAlNtHAnLjGAnJhGAjJhCAlD,TRJ1|8000|-54309,301,123885|-1125,-1323|44|57rD-8BmgxH9kBkX3M_tCwwB7czxCoyBrgBtrC8tBngB_8B2kBjcl5B-hBzc53BygBjejvBibzblyBoc_fvjBwT9Ylb2OpUztB0XjmB3Z-MzXxc4NjdrXwK9arWqJld1R6G7ZzR6F7d9MuD9ZvMoC7dzJQxcpHhBpchFnC7ZxFvEpflE1E5X7DzF5V_DvH9WtDpHpT1DxJhVlDpJ3R1DzM7UtDtNxTlD1OpS5ChO3PrClNrNxC3PzOvCjRlOlClQpM9B1P_K_B7RvL9BnS5K3B_R9Jb1J9E,
TRJ1|2170|-52677,301,125277|4276,8249|44|1mlD4qBgp2H-9ByWwsB6kCmYm0BykCwX81B4kC4W24Bm_B-Ti3BqyBiPsuBi1B8Og0B4uBgMkxBkoBsJktBimB4HwuBygByFirB8f-D8uBmUwB4gB0XMwqBkXxB6vBoN1C8gB2L5DwhB8I3EqfuHnGkhBsFtHghBmDpI6fuBpMgpBI9IuZI3KsbIpMsbGjNoaI9O0aI1TkfE3L0QG9P4UG_PkTExQmSExP6PGrL4UEuG4PEsIuPEkH2OEwFmOEwDgMCkCqMEQqMEdmLAAA,
TRJ1|894|-53540,301,127267|-2913,-9439|43|5irDokBws1HzzBkJj4B5jCoKxuC75B2H3lC52BiGrlCh0BiEnmCvrBiCl-B5jBK92B5fd9zBve5C92Bja9D9yBhWlF7vB9U_GhzBlR1IzxBxNtJ_tBxI3IlkBjHzKjnB5E7I7nBvCkC1jBJ0E3iB6B-DxiBsDoC5e0EgBnfgFV_gBsEjCxcuF3EpjBiErFra8D5CrZoDoB7UkDuBvUiDG1TsDpB_V2ClCvRyCRzQqCGrPyCZxQoCN1OoCGxO8BFjM-BD1M-BB1M4BAtLqBAnI,
TRJ1|2550|-53596,301,125279|5031,-7494|44|ljoD6tB6uyHoH2Uh9BoP6jBntD8Ngbz1CgO2WprCgR2WjvCoSoU3qC4RiQ7_BoTqOt9B4T6L53BuU0JxzByS-GjqB8VkG1sBsXwE5qBgUsC3gB0dmB9qBgYV1eoYjCtbqb1Dzb2crFrZ6Y3FnT0Z9GtRmd7IpR4b5JtP-X7JnN2YzLxN2WhMvMyUtMpLqWhPpM2T7O5K6S1PrKkR3PtJgRlRrJ2NhPvHoPnStIoP7TrImN1SnHgN5RlHmM0C1G4LqKvG0K6I5F6L-HvG8KmG_FAAA,
TRJ1|5072|-53596,301,125279|5660,-2837|44|tonD-6BgkzHgqB4oBn-BmsBipB9-B6qB4lBj6B6mB6gB3yBorBqiBt1BiuBmiBv1ByoBwc9sBqiBiWjjBolBqW5jBwoBqWnkBmmBmTvf2jB-P1awiB4NtXkhBwLlU2hBiKlSmjB0ItQqjB8G7N8eqE7J4lBmDhJwgBgBrFokBdjDudnCL-jB7E2BsZ7EqB0VrFmBsX7GoBuZlJsB2Y3KqB2StJgBuW_MoBiQxKa6S7NiBwQ1Nc8StRgBoQ5Qc4MrOW8OzSaoMxQUwNhUYyJvPQgM7UU2LjWWAAA]=] },
	yukimiya = { "skill1", [=[TRJ1|-8000|-64006,301,109665|1701,-350|44|315DqiB-70GuyBsGhVw-BuGrXuiDwH5f8hC4CjRizCaxQukC3BhJm6BhD3E8wBzEHo7BpHkD49BlK8HmrBzIsIkvBnLyMgvBXoQoiCkGudqiB8BsS4iBQkVilBrBwZomB3DiequBlH0mB4fgB2akdyBwY8eAgakdvC0YsYLwUiWB0SwXT6TqULkRwbDmXuTAsQqOAiMiSAmP4RAgPuMAuKyMA0K8JAqI0PAmN2KAgJ-JAsIkIA8GuIAiHkKAyIkIA6GiBAe,
TRJ1|8000|-64006,301,109665|1653,-531|44|tt6DgzC220GyemXzSw0B0lB1cyiC6sBlgB87B0lB9YonC6nBrWg1BoblNg0BsXhIqsBgS9Dm3B2SOoyB0OiEwnB8IgH8lB-GgJunB8E8M62B-CwXwnBLyUsjBnCoVgb9CiSktBhI6iBuiBpI4bmerJwY0a_JyV-Z1LkVykBlU2d6TxMiQqZ1SyUiRpO8N-SzRsPuV3WuRoRhUgOuO5S4LiNxS0K8RrcwOgOpYsL-L5W2JmLlXkJuKpXuIkNxgB0K6IjLmH4IoKkH2HuLoGuI-K6GsJiK2H8E-E-D,
TRJ1|2518|-64006,301,109665|8448,-3245|42|lk6Dg7But0G-6BiY9kBizByT7d41BwS9bq9B4Tzdi5CoX5hBogCgO1Ti9BoK1NswBwG_H-pCwF7E40BwBU8uBZmE2vBlDmI89BlH4PgvB3H8P0uBhK4TiiB_ImRyqBhNyYmsB1PybghBxN8UqnB5S-Y0gB9R4U-gB7U8Uid3UuSkYnTqP4XjOiPgaqJyQ0b6LwRiTiGkMgS8DuL8RqBqL4TfyMqQ5DsK0NlF0IiNnHqI0Q_MyKgLnEgHiLkEgH2JoDkGkKYuGsJpB-F0DpBqC,
TRJ1|3271|-64006,301,109665|7854,-3019|42|ln6DuiCyu0G8jB0SxXwhCmfzmB47B0angBo5C6iBnoBogCyVrXo-BkSjSi7BoOxMkmC2MhI81B6GvBi1BkE2C6pBuBiFimBNuHk3B1DwPgxBvFuRwlBlGyQymB_H0TmhC5RkoBsfrKkU2e9LgUyjBjQqX0hBjSgWuclR0Ssf5VyU8XzS0P-Z9WgRiX_WkPkZ5buQyShQkM4QqHgL0VsNmO4O2H2JyP4FkKsMwCmI-OG4JyL7ByH4JvDsG-I7E8FqJ5GiGsM7MkI0JxKqGgFqBoD,
TRJ1|5505|-64006,301,109665|5163,-2482|43|_x6DyuCuq0GogBkY7ZozC45Bn8BmnBsYpY0gB-SpSyrCooB_kB80B-YrVgvB0TnP6vBuR9LymC2UpKsuB4KzC6uBiIoB-wB0FyFmrBuCsIgvBE8MsmB7BqN6mB3DkQ-xB1HgZoxBnK-bgiBrJ4Tmd3JiRue5L8RskBpRqV-iBtTwUwanRwPoT9NqLwU3QgMkehc2R2TvUwLwTrWuLuU7agM0R1ZqK8OzX4IsNnX6HqMlXoHsLpK0GsQuQ0J2K4KoGwJgIyF4I2FkFkMwEkHgJeoF8CL2B,
TRJ1|2359|-64006,301,109665|8543,-3317|42|3j6Dm5B8s0Gu7B-WxlBwwByRzc49B-TngB4-BuS5d8_C8WrkB-xB4JnP20BmIxMg8B6GhKs7BgElFuoCcMmqBtByD2rBpD4Gs3B_GsNq0B5IuQgzB3LqVsnBvKgT2iB7KsTq1B7TghBgoB7QgZ-YpMyPuc1P6R-kBnXiXmdxUqSsYjQmP4T8CsM-UsIiN6d4K2SiQyEgKoUsD2MsPgB0JiSjBoLoXvFyO8OjGqJwOlIiJwPpJ2JgOK4I-K4C6G4KkB4G0KpB0G4KhE4GuHtC0E,
TRJ1|1006|-64006,301,109665|8938,-4131|43|vi6D4kB8k0G-wBkI9iB-1CsLz3B8nCqHpqB-3C0EjrBiiCcnb6zBjB5Ro0B3C3OwyBjErLkiCrIhJ2qB3GlDygCvMJmsBnKoDsqBrLiGq8B0BuNmuBiEuNs5B2DiVqdIkN0mBnBkTwvBhEuYwmBzF2T-mB1D8TmcsCuO6mBe6Tmf1B8P6YtD2MkY2BqMgbH6N8ZNmNmUJqKmSHqJqUDsKiTA2JqQAsIkMAmG0LA-FgQAkI4KAwFgMAkGqKAqFuJA6EyLA8F0DA8B,
TRJ1|5502|-64006,301,109665|5409,-1898|43|9r6DyuCuz0Gy4BomB1iBiqBmb7XonC0qBpjB-jCmkB7awkC0hB_W6yBgWxMsvBiSjI2sBiPzE44B4PZ4tBuK0CyvBiI-G2mB0E0I01BkD4Q-yBH4UwtBrDoXmgB_D8SmkBvGoY2rBrKggB2gBzJmYgiBxMsZkW5JwQ-pBtWofkYhPgSqUrOmPwVlRgQkX9UqRmY7YgS6S1ViO-QzV0MsPzVuL6S5diOsMlVmJwMrXsJ4L9X4IoO5B0K2M0MuJ8JoKsH-H4G-F4HoF4FyJ8DkHwIesG8FbsE]=] },
	rin = { "skill3", [=[TRJ1|3134|-45834,301,99436|-7476,4130|43|577CqzB0yiG3rC0d4CrxCifiFjhD0jB4Jz0D0oByRtmCgYiMpHwCoBpBOIruCmVqc7lEkiB21B7gCuO0fryB2HiiBzgBmD4ajiByB8gBziBpB-oB_VxC4exRzD2cvR1FqiBvPtHykBlN_IsmBrOpN0uBhLtMokB3HnKuZzJvOufhMnVynBlHpOyXjItS2arIpVsbnG3RuU5GxVsWvGzWsVrFzUyRlF7ViRzFxXsSvEC2OjE0JwNhEkKqNlE0I6N1D2FkM1DwDiM_CiB8JlDVsKpBhBsE,TRJ1|-7988|-55163,301,104390|66,1755|43|xusD2jB4puGhWwK2yBvuB8V41DtfyOy5C3eiOqkDlW4J63CpOgG6oC9IsDm8B1G-B0qCnBP65BoCrCm4BuF9DwyBsGjEklBwNlIg4BmOpIipB0RjKkqByXnN0sBgX5M-jBgWlMigB8G5DgKoBX8Bk9BrN-9BgoB_B0oBkckE8csXqDgY-UqBwVoUP6U-SvCuTwSxEgT8ShHuT4N5GkOmOxByOyNgD-N2M8BiN-NDqOsNnC4NgJrDoJmMKwMkHSsHuIN0IsHtByHsIK0IwHL2H,TRJ1|8000|-54842,301,112978|114,1733|43|j7rDw_Bw2-GrhB-qB4gCtjBswByrC_vB8mC2zD1V2jBs9B7VopBirCxO-hBkiClJ2e2gC_D-V2xBe4W65B6C0MgjBgIgPqvB2MmMuuBmOmIsmBuRmF-iBiUkDkhBwVeydmZdyd0YxC2Y4alE6XodvGqZ0ZzHkWuX5ImUmYjL8U0T5K-Q4TvMgR2VhQ4SuQ7NmOgQrP4NoRxS8O8V_a8SwM1R4KoM5SyK4M3VgL-MvYmL6KpWqJyJxVoI8IxV0H4J_ZuIyJ3boIqF3Q0EiHxXiGmFvSuE,TRJ1|6857|-54842,301,112978|480,3622|44|v0rDm-Bs4-G7S-c0uB3lB0_BuqDrZmuB0vCpW4vBw2ClOukBilC3JiiBwkC5E4bm7BRiVowBoDiXi5BsDsQ2pBuL-N8sB-M2LqpBwRiKwqBuRsG4hBiVoE-gBkYkCmfuYA2akiBtC0fgd9DyWkhBrG-XscrHqU8cxJ2Uqa5K8S2WnLqQwVnMsPgUpNqO0S_NsN0RjP0MmRrQqMuM_M-IuU5X2O-MjRoJgP5V4K8L5SwI6NlY-JuL7VmIiLjX8HkKnXqHuK7ZwH8I5XqGuI1YiGuHtXsFAAA,TRJ1|5662|-54842,301,112978|826,5440|44|hzrDs8B-5-GpQoZwrB3b6rBksC5ZmxB07C5Q0iBiiCxR2qBi1CjNsqBs5C7DmckhCPwUgyBiD8SmyBqGuQ6vBkIiNypBwK8JykBuR8LsxBsGkEwRqBc2DIEUuyCkFyrD4hB9BkiByfpE8Z0dzFsV-fhIwW8c1JoU0bnLuT-WlLkQqY5NiR8VrOsPoX1RqQsPpN6KqRtQmMiTtUsN2Q_T4LwOnTkKuOjVmK0PrZgL2K_SuH0MvY8IsKjWqHuK9XqHkKtZkHiJtYsGmI9X4FgG_PoEAAA,TRJ1|5220|-54842,301,112978|1240,6002|43|xvrD87Bk8-GjOoZ6tB3aq0BgiD5T-rBi1C5S0yBumD_I-hByoC3DsZy5BPmc8jC0C-RuuBwF2R-wB2JkRi0BkL2M-qBmOsK4oB4SyImpBiY0GmqBiYmDgiBuba8fwbjBmbod_CwYmjBtFmZ2epG4T2gBzI2UwcvJgS-YjK6PyarM6QsbvPqRsfhV6TkT_OkMkQlOmKsQ5PsKiUzV0M6S1W-LqMtQ6H6OxVsJsOjXiJ4NpY2IwJ_RgG0MnagIiK9WsG4Kta6G6JhamG8IpN0F-DqDwC,TRJ1|2752|-54842,301,112978|1838,8676|44|turD8wB6h_GpNkS6wBlZslBupDlQibqwCnO0b82ClLwe6oDhEsS2kCSyQwmCoDsNy-BwG8IqyBkK6Hm1BiO4F00B6PiD4sB-UiB8uB-c7B0yBqU9CidygBrGqnB6WtFoXwdhImaiiBnKka8dlK-Uwc9K4TyhBvPoX2etQmVuXvOmQsVzO6O4U7PqO0fnb8V8SvSgNoQ3RqLuS3V2MmSzX0MoOvK6JkN8FiJyMgJ2I4O8JmK2N6GuJmL8D4HyJ0B0GsJGwG0J3B0G0IlD-FmI5E2F0BjBkB]=] },
	karasu = { "skill3", [=[TRJ1|8000|-54942,301,119074|-1469,-926|44|r9sDktC8kmH1RmW1hB9f6kBz4Bhb8dtuBrhB8hBx1B9hBwf3yB5cyYroBjeoXnnBjnBobrvB7emSlhB5S-J5SxdyNjbhkB6NxdvX6GxQ7XyFjP3XkErNxX2CtL_ZoBzKtYFlIpRJzF5CBdZAHndnGxCr2B1MnEzd_JtB9U7IXvRjJTnRpKRxUrOT7RjOR9OrNPhQlQPjN1ON_MhQN1MjRLxJhOJrM9TNjKzRJ9J5SJ5H7PH1I_SJhHvQFlIxUH3BvEB,TRJ1|-8000|-54942,301,119074|-1618,-630|44|x9sDygBopnHliB6J3lBlvBqL_wBxvBuK_vB5wBuJrvBl3B6IhzBvtB4F7nBxuBmErmBvoBqCtf_mBgBzcpmBP_Z1mB3BtY1tBhEhaxjBxElSxlBrGjR_hBnHrN5kBrJnMnhB_J9I5hBzLhH1arK3D1cpMtC7Y3IV_a0Dahb-FmCrXqEgCtXkDgC5SsB0B5YEkCtUtB4BnT7C2BhSjEwBvRvFwBvP3FsB5PoBsBpOgCmBxOaoBzLNgBpNhCmB_LvCgBxLMgBtKCepJfYpKHexEDM,TRJ1|5090|-54942,301,119074|-5777,-2529|43|7rtDioCwrmH_cmYxlBnpBogB5yB1sBihB30B51B2kBz7BtlBqX7mBpxBwbjvBziB2Rhf1fqOlajqByQ1fzcyJvTndsIlSrnB6IvVjgBsFlPta0CpK7ZmBvI3aBhHzaxBpF_Z9CpD1ZrExBtYvFI9Y_G8BrVpHiC7V9ImCxVpKmC5StK8BhRzK2BtU1OiCjQ_M0BzS7Q8B1O_OuBnPhRyB7LxOmBtOvTuB1LjRmB7KzRiB1J3QgBvJ1RezJlTe9JxVgB1J1WgBpInIaAAA,TRJ1|4207|-54942,301,119074|-6887,-2769|42|1wtD4kCgsmH7boUthB_sBwepzBl5BokB_9B5eqS7f1xBobvwB_sBkW7oB3iBuPrd3wBiTjmBjd8J7UnfsJ5U1tB-K_a9bkFzOhnB6EvR5hBiCtM1iBErKrZlB_F1YxC_DrahE1ChiBpHZxXtGkBpXzHwChYtJ8CzWrK4CtS3JmC5T7LsCjT_MqC5RxNkChRzOiClQnP-BtRrSkC9L3NuBlQ1U-BzKzOqBpN9TyBpMnUwB3MhXyBtJlSkBtIxMgBxKmGoB1J4KmB_CmDM,TRJ1|2129|-54942,301,119074|-8883,-2813|43|n_sD0nBqsnHvlByPplB_kCiZ9_B1hBwLre1nCmWr9BrqByLniB3zBmMrnBh0BsKhlBlsBmHrd1uBuFncvjB-C7ThlByB5S9jBErQ3jBpBrO3yB3E1QzfrEvI3blF3FndxGxErgB_I5CrY9HTpctKc_YpKoCzarMgEnY1M8DpZ9OkEjSzLgD7SxNkDnSpO-CtS9NiD5WgD4D7OuGuC_RmH-CpQmF0CzPmDyC5OoBuCnNNmC3MhCiCtLtD8B9LpFgC_LtH-BnJ7GwBhHzFmBAAA,TRJ1|6545|-54942,301,119074|-3929,-1351|43|z2sD42BgunHhkBgftpBtqByiBtuB5lBsd3nB9sBmhBntBn1BukBhyB7uBud9oBvrBoZxjBzjBsStazjB4QtY7vByTrdpc4JlPhiBkKrQ5ZoG3KnjBsGjM_c6DlI_f8BpGrYAlDvWjBxBjiB9DMxTvD0BhalGgE3UjG-D5V_HoE3T1I8DpSrJyDzShL0DpLvHoCpW3QsE5OzM8CjNvMyCjP9P-CjMhOsCjMtPsChLnPkC5MrTwChKxQgC3KnTkC9HnPwBxKjWiCxIlT2BjJpW6BpElLa,TRJ1|5428|-54942,301,119074|-5521,-1898|43|x3sDi1B4tnHziBoc5nBxpBkfpsBx_ButBnhCr1BmjBpzBrjB2V_f9jByU3eroBuVvgBvlBkShcvrB6S7dxdkLpSlgB2KnSvhBuJ9QnhB2H3OnemFpL5dwDnJ7c8BhHtaI1EtanB9C3ZzCjBnZ_DUlYlFmCnZ7GgE3T1G2DzV1IgE3TlJ2DhRpJmD_QtKmD_U5O-D3S_OwDnS3QuDjRzRmDnNnPuC_N3R0ClKhO-B7L3RmCrLtSkC1K7SgC5K5UgCxJ9T6BvI_SyBzJvX6BvCnGQ,TRJ1|4960|-54942,301,119074|-6115,-2146|42|53sDg0BstnHjgB8YvkBjkB0atnBt0BukBv2BhrBwchrBnqBia9nBrqBmY3lBtnB6U_gBvmBwS_dnlBmQ_avkBiOlY1jB8LtVvkBuK7TnfmH7OvnBwG1PtiB-DvL3XmBjG3aApFjgB3BlEnWtCrBjY5DFvbhGgCjV5F8C5X9HkExVzI4DnV_J4DhYnNoErS5LmDtR1MiD7NnLuCpWlU-DpO1OwC9OjR0CrN7QqClR7XiD3M1TmC_K5S-BvIpPwB5LtXiCxJrU2B7KrZ-B1EhJa,TRJ1|4648|-54942,301,119074|-6511,-2241|42|r4sDkzB0tnH7lBicjqBvxBuiBp0B51BojBl2BxyB-enwBxnBsWxjB5mBsU7gB1lBmShe3qB6S7fhlBuOrZxiB4LvVztBmNzZzgBsH3P7euFjNnjBqEzM3a-B9HtdS5GvfrB7E1e9C5CjY7DL1ZvFsBjYtG6CtXzHgE9VxI8DvUtJ2D9UhL2DjTzLuD1S9MqD9QlNgD5P3N6CxP7O6ChMzMkCtQlT-CjO_RwCxLnQiCpNpUsC5NtXuCzKvT-BjLtW-BxJ1U2B3J5N4BxD0DU,TRJ1|4102|-54942,301,119074|-7163,-2369|42|h6sD6xButnH9jBuYvmB7zBqhBj1Bh0Bsf5yBlvBuaxrB7nB6U_iBrtBgW1lBnwBoVtlBvqBwQne7kB2MnY_lBqL5WzwB2L3Z9dyF7N5fuE9MprBwDtO5aWjHndX7F3mBtD7E3d7Ef_azFUxXpGoCvXxH4DjdvLqF3V_JgE3U_K4DlT5LyD_SnNuDxR1NoDpQhO-C5PjP-CrOnP0C5O9Q2CtRxWmDtM1RqCnK1P8BhMhUmCpLvUkCxJzS2BhLnGiCnI8HwB9I2J0BAAA]=] },
}

local ALPHA = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local AIDX = {}
for i = 1, #ALPHA do AIDX[ALPHA:sub(i, i)] = i - 1 end
local function decodeTRJ(tok)
	local p = tok:split("|")
	local n = tonumber(p[5])
	if p[1] ~= "TRJ1" or not n or not p[6] then return end
	local pp, lk = p[3]:split(","), p[4]:split(",")
	local pos = Vector3.new(tonumber(pp[1]), tonumber(pp[2]), tonumber(pp[3])) / 100
	local f = Vector3.new(tonumber(lk[1]) / 1e4, 0, tonumber(lk[2]) / 1e4)
	f = f.Magnitude < 1e-3 and Vector3.new(0, 0, -1) or f.Unit
	local r = Vector3.new(-f.Z, 0, f.X)
	local vals, v, m = {}, 0, 1
	for c in p[6]:gmatch(".") do
		local d = AIDX[c]
		if not d then return end
		v += (d % 32) * m
		if d >= 32 then m *= 32 else
			vals[#vals + 1] = v % 2 == 1 and -(v + 1) / 2 or v / 2
			v, m = 0, 1
		end
	end
	if m ~= 1 or #vals ~= n * 3 then return end
	local out, x, y, z = {}, 0, 0, 0
	for i = 1, n do
		x += vals[i * 3 - 2]
		y += vals[i * 3 - 1]
		z += vals[i * 3]
		local d = Vector3.new(x, y, z) / 100 - pos
		out[i] = Vector3.new(d:Dot(r), d.Y, -d:Dot(f))
	end
	return tonumber(p[2]) / 100, out
end

local RESAMPLE = 80
local styleShots = {}
for style, entry in pairs(SHOT_DATA) do
	local anchors = {}
	for tok in entry[2]:gsub(",%s*TRJ1", "\nTRJ1"):gmatch("TRJ1|[%w%-_|,]+") do
		local pitch, rel = decodeTRJ(tok)
		if pitch and #rel > 1 then
			local pts = {}
			for k = 1, RESAMPLE do
				local xk = (k - 1) / (RESAMPLE - 1) * (#rel - 1) + 1
				local i = math.min(math.floor(xk), #rel - 1)
				pts[k] = rel[i]:Lerp(rel[i + 1], xk - i)
			end
			table.insert(anchors, { pitch = math.max(pitch, 3), pts = pts })
		end
	end
	table.sort(anchors, function(a, b) return a.pitch < b.pitch end)
	if #anchors > 0 then styleShots[style] = { skill = entry[1], anchors = anchors } end
end

local function blendShot(shot, pitch)
	local a = shot.anchors
	pitch = math.clamp(pitch, a[1].pitch, a[#a].pitch)
	local lo, hi = a[1], a[1]
	for i = 1, #a - 1 do
		if pitch <= a[i + 1].pitch then lo, hi = a[i], a[i + 1] break end
		lo, hi = a[#a], a[#a]
	end
	local t = hi.pitch > lo.pitch and (pitch - lo.pitch) / (hi.pitch - lo.pitch) or 0
	local out = {}
	for k = 1, RESAMPLE do out[k] = lo.pts[k]:Lerp(hi.pts[k], t) end
	return out
end
assert(styleShots.kaiser and #styleShots.kaiser.anchors >= 2, "shot data decode failed")

local function wsv() return RS.workspace end
local function char() return LP.Character end
local function hrp(c) c = c or char() return c and c:FindFirstChild("HumanoidRootPart") end
local function holder() return wsv().ballHolder.Value end
local function ballCF() return RS:FindFirstChild("CFBall") end
local function sameTeam(a, b) local ok, r = pcall(AU.checksameTeam, a, b) return ok and r end
local function teamOf(c) local st = c and c:FindFirstChild("state") return st and st.team.Value or "" end
local function inGame(c) local st = c and c:FindFirstChild("state") return st and st.ingame.Value end

local inst
local function getInst()
	if inst and inst.player == LP then return inst end
	for _, v in ipairs(getgc(true)) do
		if type(v) == "table" and rawget(v, "cooldowntable") and rawget(v, "player") == LP then inst = v return v end
	end
end

local function goals()
	local m = workspace:FindFirstChild("map")
	return m and m:FindFirstChild("Agoal"), m and m:FindFirstChild("Bgoal")
end
local function enemyGoal()
	local a, b = goals()
	if not (a and b) then return end
	local my = teamOf(char())
	local gk = workspace:FindFirstChild("gks") and workspace.gks:FindFirstChild(my)
	local gkr = gk and hrp(gk)
	if gkr then
		return ((gkr.Position - a.Position).Magnitude < (gkr.Position - b.Position).Magnitude) and b or a
	end
	return my == "A" and b or a
end
local function enemyKeeper(goal)
	local best, bd
	for _, c in ipairs(workspace.characters:GetChildren()) do
		local r = hrp(c)
		if r and c ~= char() and not sameTeam(char(), c) then
			local d = (r.Position - goal.Position).Magnitude
			if d < 40 and (not bd or d < bd) then best, bd = r, d end
		end
	end
	local my = teamOf(char())
	for _, gk in ipairs(workspace:FindFirstChild("gks") and workspace.gks:GetChildren() or {}) do
		local r = hrp(gk)
		if gk.Name ~= my and r then
			local d = (r.Position - goal.Position).Magnitude
			if d < 40 and (not bd or d < bd) then best, bd = r, d end
		end
	end
	return best
end
local function mouthOf(g)
	local c = workspace.map:FindFirstChild("centrePoint")
	local s = math.sign((c and c.Position.Z or 1274) - g.Position.Z)
	return {
		g = g, z = g.Position.Z + s * g.Size.Z / 2, x = g.Position.X, half = g.Size.X / 2,
		bottom = g.Position.Y - g.Size.Y / 2, top = g.Position.Y + g.Size.Y / 2, into = Vector3.new(0, 0, -s),
	}
end
local function insideMouth(m, p, margin)
	return math.abs(p.X - m.x) <= m.half - margin and p.Y <= m.top - margin and p.Y >= m.bottom + 0.3
end

local function aimPoint(skill, inset, from)
	local g = enemyGoal()
	if not g then return end
	local m = mouthOf(g)
	local kp = enemyKeeper(g)
	local side = (kp and kp.Position.X - m.x > 0) and -1 or 1
	if cfg.cornerSide == "Far Post" and from and math.abs(from.X - m.x) > 4 then side = from.X < m.x and 1 or -1 end
	if cfg.cornerSide == "Left" then side = -1 elseif cfg.cornerSide == "Right" then side = 1 end
	local x = m.x + side * math.max(m.half - cfg.aimMargin - (inset or 0), 0)
	local spot = skill and cfg.skillSpot or cfg.kickSpot
	local y = spot == "Top Corner" and m.top - cfg.topMargin - (inset or 0) * 0.25 or m.bottom + cfg.aimHeight
	return Vector3.new(x, y, m.z), m, side
end

local function simulate(pos, dir, power, curve, maxTime)
	local cf = CFrame.new(pos, pos + dir)
	local t1 = {
		Velocity = cf.LookVector * math.clamp((power or 0) / 10, 1, math.huge) * 50,
		CFrame = cf * CFrame.new(0, 0, -4),
		IsCurve = curve, Speed = 1.5, gravity = Vector3.new(0, -workspace.Gravity * 2.5, 0),
		curveTime = 0.5, curvePower = 1, DoLoopty = false, maxTime = maxTime or 3,
	}
	local ok, pts = pcall(TP.Simulate, t1)
	return ok and pts or {}
end
local function simulateBall(pos, vel, maxTime)
	if vel.Magnitude < 0.5 then return {} end
	local cf = CFrame.new(pos, pos + vel)
	local t1 = {
		Velocity = vel, CFrame = cf, IsCurve = false, Speed = 1.5,
		gravity = Vector3.new(0, -workspace.Gravity * 2.5, 0), curveTime = 0.5, curvePower = 1, maxTime = maxTime or 2,
	}
	local ok, pts = pcall(TP.Simulate, t1)
	return ok and pts or {}
end

local function vpos(p) return typeof(p) == "Vector3" and p or p.Position end
local function crossing(pts, z, from)
	local s = math.sign(z - from.Z)
	for i = 2, #pts do
		local a, b = vpos(pts[i - 1]), vpos(pts[i])
		if (b.Z - z) * s >= 0 and (a.Z - z) * s < 0 then
			local t = (z - a.Z) / (b.Z - a.Z)
			return a:Lerp(b, t), (b - a).Unit, i
		end
	end
end

local function solveKick(pos, target, power, curve)
	local flat = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z)
	local yaw = math.atan2(-flat.X, -flat.Z)
	local pitch = 0.12
	local function dirOf(y, p)
		local f = Vector3.new(-math.sin(y), 0, -math.cos(y))
		return (f + Vector3.new(0, p, 0)).Unit
	end
	local function err(y, p)
		local c = crossing(simulate(pos, dirOf(y, p), power, curve, 1.6), target.Z, pos)
		if not c then return nil end
		return c.X - target.X, c.Y - target.Y
	end
	if curve then
		local by, bp, be = yaw, pitch, math.huge
		for dy = -0.7, 0.7, 0.175 do
			for _, p in ipairs({ 0.08, 0.22 }) do
				local ex, ey = err(yaw + dy, p)
				if ex and ex * ex + ey * ey < be then by, bp, be = yaw + dy, p, ex * ex + ey * ey end
			end
		end
		if be == math.huge then return nil end
		yaw, pitch = by, bp
	end
	local ex, ey = err(yaw, pitch)
	if not ex then return nil end
	for _ = 1, 10 do
		if math.abs(ex) < 0.3 and math.abs(ey) < 0.3 then break end
		local h = 0.002
		local ax, ay = err(yaw + h, pitch)
		local bx, by = err(yaw, pitch + h)
		if not (ax and bx) then break end
		local j11, j12, j21, j22 = (ax - ex) / h, (bx - ex) / h, (ay - ey) / h, (by - ey) / h
		local det = j11 * j22 - j12 * j21
		if math.abs(det) < 1e-6 then break end
		local sy, sp = (j22 * ex - j12 * ey) / det, (-j21 * ex + j11 * ey) / det
		local moved = false
		for _ = 1, 5 do
			local ny, np = yaw - sy, math.clamp(pitch - sp, -0.3, 1.5)
			local nx, nz = err(ny, np)
			if nx and nx * nx + nz * nz < ex * ex + ey * ey then
				yaw, pitch, ex, ey, moved = ny, np, nx, nz, true
				break
			end
			sy, sp = sy / 2, sp / 2
		end
		if not moved then break end
	end
	if math.abs(ex) > 3 or math.abs(ey) > 3 then return nil end
	return dirOf(yaw, pitch)
end

local function templateKey(name) return (getInst() and inst.style or "?") .. "/" .. name end
local function yawCF(pos, heading) return CFrame.new(pos) * CFrame.Angles(0, heading, 0) end
local function headingOf(v) return math.atan2(-v.X, -v.Z) end

local tplCache = setmetatable({}, { __mode = "k" })
local function tplPts(tpl)
	if not tplCache[tpl] then
		local v = {}
		for i, p in ipairs(tpl.pts) do v[i] = Vector3.new(p[1], p[2], p[3]) end
		tplCache[tpl] = v
	end
	return tplCache[tpl]
end

local function pointAtDist(pts, D)
	local prev
	for _, l in ipairs(pts) do
		local hd = Vector3.new(l.X, 0, l.Z).Magnitude
		if hd >= D then
			if not prev then return l end
			local pd = Vector3.new(prev.X, 0, prev.Z).Magnitude
			return prev:Lerp(l, (D - pd) / math.max(hd - pd, 1e-3))
		end
		prev = l
	end
end

local function solveTemplate(pts, pos, target)
	local D = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z).Magnitude
	local l = pointAtDist(pts, D)
	if not l then return nil end
	return headingOf(target - pos) - headingOf(Vector3.new(l.X, 0, l.Z)), l
end

local function solveStyle(shot, pos, target)
	local D = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z).Magnitude
	local a = shot.anchors
	local best, bestErr
	for pitch = a[1].pitch, a[#a].pitch, 0.5 do
		local l = pointAtDist(blendShot(shot, pitch), D)
		if l then
			local e = math.abs(pos.Y + l.Y - target.Y)
			if not bestErr or e < bestErr then best, bestErr = pitch, e end
		end
	end
	if not best then return nil end
	local heading = solveTemplate(blendShot(shot, best), pos, target)
	return heading, best, bestErr
end

local CURVES = { Auto = { "left", true, false }, Left = { "left" }, Right = { true }, Straight = { false } }
local function bendX(pts, idx)
	local p1, p2 = vpos(pts[1]), vpos(pts[math.min(3, #pts)])
	local q1, q2 = vpos(pts[math.max(idx - 2, 1)]), vpos(pts[idx])
	return (q2 - q1).Unit.X - (p2 - p1).Unit.X
end
local function solveKickBest(pos, power, quick, yield)
	local best
	for inset = 0, 12, quick and 4 or 2 do
		local target, m, side = aimPoint(false, inset, pos)
		if not target then return end
		for _, curve in ipairs(CURVES[cfg.kickCurve] or CURVES.Auto) do
			local cv = curve or nil
			local dir = solveKick(pos, target, power, cv)
			if yield then task.wait() end
			if dir then
				local pts = simulate(pos, dir, power, cv, 1.6)
				local c, d, idx = crossing(pts, m.z, pos)
				if c and insideMouth(m, c, 1) and (c - target).Magnitude < 3 then
					local bendsRight = cv and cfg.kickCurve == "Auto" and bendX(pts, idx) * side > 0
					if not cv or cfg.kickCurve ~= "Auto" or bendsRight then
						local score = d:Dot(m.into) + (cv and 1 or 0)
						if not best or score > best.score then best = { dir = dir, curve = cv, pts = pts, score = score, hit = c } end
					end
				end
			end
		end
		if best then return best end
	end
end

local CALIB_FILE = "azurelatch_calib.json"
local calib = { flip = false }
pcall(function() if isfile(CALIB_FILE) then calib = HttpService:JSONDecode(readfile(CALIB_FILE)) end end)
local function mirrorCurve(c)
	if c == "left" then return true elseif c == true then return "left" end
	return c
end
local function pitchBias(style)
	local learned = cfg.heightLearn and calib.pitch and calib.pitch[style] or 0
	return (cfg.heightTrim or 0) + learned
end
local function matchPitch(shot, D, h)
	local best, be
	for p = shot.anchors[1].pitch, shot.anchors[#shot.anchors].pitch, 0.5 do
		local l = pointAtDist(blendShot(shot, p), D)
		if l then
			local e = math.abs(l.Y - h)
			if not be or e < be then best, be = p, e end
		end
	end
	return best
end
for style, shot in pairs(styleShots) do
	local a = shot.anchors
	local want = (a[1].pitch + a[#a].pitch) / 2
	local D = 60
	local l = pointAtDist(blendShot(shot, want), D)
	if l then
		local got = matchPitch(shot, D, l.Y)
		assert(got and math.abs(pointAtDist(blendShot(shot, got), D).Y - l.Y) < 1, "pitch match self-check failed " .. style)
	end
end
local function toServerCurve(c)
	if calib.flip then return mirrorCurve(c) end
	return c
end

local function solvePathBest(pathAt, pmin, pmax, pos)
	local cache = {}
	local function at(p) cache[p] = cache[p] or pathAt(p) return cache[p] end
	for inset = 0, 12, 1.5 do
		local target, m = aimPoint(true, inset, pos)
		if not target then return end
		local D = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z).Magnitude
		local bp, be
		for p = pmin, pmax, 0.5 do
			local l = pointAtDist(at(p), D)
			if l then
				local e = math.abs(pos.Y + l.Y - target.Y)
				if not be or e < be then bp, be = p, e end
			end
			if pmin == pmax then break end
		end
		if bp then
			local heading = solveTemplate(at(bp), pos, target)
			if heading then
				local o, world = yawCF(pos, heading), {}
				for i, l in ipairs(at(bp)) do world[i] = o:PointToWorldSpace(l) end
				local c = crossing(world, m.z, pos)
				if c and insideMouth(m, c, 1) then return { heading = heading, pitch = bp, pts = world, hit = c } end
			end
		end
	end
end

local function skillPathFor(style, name)
	local tpl = templates[style .. "/" .. name]
	if tpl then
		local pts = tplPts(tpl)
		return function() return pts end, 0, 0, tpl.dy or 0.15
	end
	local shot = styleShots[style]
	if shot and shot.skill == name then
		return function(p) return blendShot(shot, p) end, shot.anchors[1].pitch, shot.anchors[#shot.anchors].pitch
	end
end

S.t = { simulate = simulate, solveKick = solveKick, crossing = crossing, aimPoint = aimPoint, templates = templates, solveStyle = solveStyle, styleShots = styleShots, blendShot = blendShot, solveKickBest = solveKickBest, solvePathBest = solvePathBest, skillPathFor = skillPathFor, mouthOf = mouthOf }

local override
local function setOverride(heading, dirY, dur)
	local f = Vector3.new(-math.sin(heading), 0, -math.cos(heading))
	local y = math.clamp(dirY or 0, -0.99, 0.99)
	local cosP = math.sqrt(1 - y * y)
	override = { heading = heading, dir = Vector3.new(f.X, y, f.Z), camDir = Vector3.new(f.X * cosP, y, f.Z * cosP), untilT = os.clock() + dur }
end

local oldSend = B.senduse
local oldCd = B.findCooldown
local cfPacket = P.bytenet_clientCFrame
local oldCF = cfPacket and cfPacket.send
local pending

local SKILLS = { skill1 = true, skill2 = true, skill3 = true, skill4 = true, skill5 = true, Tspecialer = true, baseAwaken = true }

B.findCooldown = function(self, name, ...)
	if cfg.noCooldown and alive() and self.player == LP then return false end
	return oldCd(self, name, ...)
end

if oldCF then
	cfPacket.send = function(data, ...)
		if alive() and override and os.clock() < override.untilT and type(data) == "table" then
			local cp = Cam.CFrame.Position
			data = { adjustedDirection = override.dir, camCFrame = CFrame.lookAt(cp, cp + override.camDir) }
		end
		return oldCF(data, ...)
	end
end

B.senduse = function(self, a, ...)
	if not alive() or type(a) ~= "table" or self.player ~= LP then return oldSend(self, a, ...) end
	local name = a[1]
	local c, r = self.character, self.humanoidRootPart
	local hasBall = c and AU.checkball(c)
	if name == "kick" and hasBall and a[5] ~= true then
		if cfg.fullPower then a[2] = 95 end
		if cfg.silentAim and r then
			local ck = S.kickCache
			local sol
			if ck and os.clock() - ck.t < 0.4 and ck.power == a[2] and (ck.pos - r.Position).Magnitude < 4 then
				sol = ck.sol
			else
				sol = solveKickBest(r.Position, a[2], true)
			end
			local target = aimPoint(nil, nil, r.Position)
			if sol then
				a[3], a[4] = toServerCurve(sol.curve) or false, sol.dir
			elseif target then
				local flat = Vector3.new(target.X - r.Position.X, 0, target.Z - r.Position.Z).Unit
				local y = typeof(a[4]) == "Vector3" and a[4].Y or 0.1
				a[4] = Vector3.new(flat.X * math.sqrt(1 - y * y), y, flat.Z * math.sqrt(1 - y * y))
			end
			if sol or target then
				setOverride(headingOf(a[4]), a[4].Y, 0.4)
				r.CFrame = yawCF(r.Position, headingOf(a[4]))
			end
		end
		pending = { name = "kick", key = templateKey("kick"), t = os.clock(), pos = r and r.Position, dir = typeof(a[4]) == "Vector3" and a[4], power = a[2], curve = a[3] }
	elseif SKILLS[name] and hasBall then
		local key = templateKey(name)
		local style = self.style
		local sentDy = Cam.CFrame.LookVector.Y
		pending = { name = name, key = key, t = os.clock(), style = style, dy = sentDy }
		local pathAt, pmin, pmax, fixedDy = skillPathFor(style, name)
		if cfg.skillAim and r and pathAt then
			local sol = solvePathBest(pathAt, pmin, pmax, r.Position)
			local heading = sol and sol.heading
			local dy = sol and (fixedDy or math.sin(math.rad(sol.pitch - pitchBias(style))))
			if heading then
				pending.dy = dy
				setOverride(heading, dy, 2.5)
				r.CFrame = yawCF(r.Position, heading)
				oldCF({ adjustedDirection = override.dir, camCFrame = CFrame.lookAt(Cam.CFrame.Position, Cam.CFrame.Position + override.camDir) })
				task.wait(0.05)
			end
		end
	end
	return oldSend(self, a, ...)
end

local folder = Instance.new("Folder")
folder.Name = "EzeAzure"
folder.Parent = workspace
local lines = {}
local function newPart(parent)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Parent = parent
	return p
end
local function lineSet(id)
	local set = lines[id]
	if not set then
		local model = Instance.new("Model")
		model.Name = id
		model.Parent = folder
		local hl = Instance.new("Highlight")
		hl.DepthMode, hl.FillTransparency, hl.OutlineTransparency = Enum.HighlightDepthMode.AlwaysOnTop, 0.35, 1
		hl.Adornee, hl.Parent = model, model
		local marker = newPart(model)
		marker.Shape, marker.Size, marker.Transparency = Enum.PartType.Ball, Vector3.new(2.2, 2.2, 2.2), 1
		set = { parts = {}, model = model, hl = hl, marker = marker }
		lines[id] = set
	end
	return set
end
local function drawPath(id, pts, color, markerAt, markerColor)
	local set = lineSet(id)
	local n = 0
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local d = b - a
		if d.Magnitude > 0.05 then
			n += 1
			local p = set.parts[n] or newPart(set.model)
			set.parts[n] = p
			p.Color = color
			p.Transparency = 0.2
			p.Size = Vector3.new(0.3, 0.3, d.Magnitude)
			p.CFrame = CFrame.lookAt(b, a) + (a - b) / 2
		end
	end
	for i = n + 1, #set.parts do set.parts[i].Transparency = 1 end
	set.hl.FillColor = color
	set.hl.Enabled = n > 0
	set.marker.Transparency = markerAt and 0 or 1
	if markerAt then
		set.marker.Position = markerAt
		set.marker.Color = markerColor or color
	end
end
local function hidePath(id)
	local set = lines[id]
	if set then
		for _, p in ipairs(set.parts) do p.Transparency = 1 end
		set.marker.Transparency = 1
		set.hl.Enabled = false
	end
end

local RED, GREEN = Color3.fromRGB(255, 40, 40), Color3.fromRGB(40, 255, 90)
local obstacleParams = RaycastParams.new()
obstacleParams.FilterType = Enum.RaycastFilterType.Exclude
obstacleParams.RespectCanCollide = true
local function finishPath(pts, from)
	local list = {}
	for i, p in ipairs(pts) do list[i] = vpos(p) end
	local g = enemyGoal()
	local m = g and mouthOf(g)
	local ex = { folder, workspace.Terrain }
	if char() then table.insert(ex, char()) end
	if g then table.insert(ex, g) end
	obstacleParams.FilterDescendantsInstances = ex
	local out = { list[1] }
	for i = 2, #list do
		local a, b = list[i - 1], list[i]
		if m and (b.Z - m.z) * (m.z - from.Z) >= 0 and (a.Z - m.z) * (m.z - from.Z) < 0 then
			local c = a:Lerp(b, (m.z - a.Z) / (b.Z - a.Z))
			if insideMouth(m, c, 0.5) then
				out[#out + 1] = c
				return out, c, GREEN
			end
		end
		local hit = workspace:Raycast(a, b - a, obstacleParams)
		if hit and hit.Normal.Y < 0.7 then
			out[#out + 1] = hit.Position
			return out, hit.Position, RED
		end
		out[#out + 1] = b
	end
	return out
end

local chargeStart
local function livePower()
	if cfg.fullPower then return 95 end
	if not chargeStart then return 29 end
	local t = os.clock() - chargeStart
	return t >= 0.25 and 95 or t > 0.125 and 40 or 29
end
local function posList(pts)
	local out = {}
	for i, p in ipairs(pts) do out[i] = p.Position end
	return out
end

local function setHL(model, on, color, key)
	key = key or model
	local h = S.hl[key]
	if not on then
		if h then h:Destroy() S.hl[key] = nil end
		return
	end
	if not h or not h.Parent then
		h = Instance.new("Highlight")
		h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		h.FillTransparency = 0.6
		h.Parent = folder
		S.hl[key] = h
	end
	h.Adornee = model
	h.FillColor = color
	h.OutlineColor = color
end

local TEAM_C, ENEMY_C, BALL_C = Color3.fromRGB(70, 160, 255), Color3.fromRGB(255, 70, 70), Color3.fromRGB(255, 210, 40)

local function visualBall()
	for _, x in ipairs(workspace.Terrain:GetChildren()) do
		if x.Name == "Ball" and x:IsA("BasePart") then return x end
	end
end

local function visuals()
	local me = char()
	local h = holder()
	local seen = {}
	for _, c in ipairs(workspace.characters:GetChildren()) do
		if c ~= me and c:FindFirstChild("HumanoidRootPart") then
			seen[c] = true
			local isHolder = cfg.ballEsp and c == h
			local isTeam = inGame(c) and inGame(me) and sameTeam(me, c)
			setHL(c, isHolder or (cfg.teamEsp and inGame(c)), isHolder and BALL_C or (isTeam and TEAM_C or ENEMY_C))
		end
	end
	for k in pairs(S.hl) do
		if typeof(k) == "Instance" and k:IsA("Model") and not seen[k] then setHL(k, false) end
	end
	local vb = visualBall()
	setHL(vb, cfg.ballEsp and vb ~= nil and h == nil, BALL_C, "ball")
	local bb = S.ballBB
	if cfg.ballEsp and vb and not h then
		if not bb then
			bb = Instance.new("BillboardGui")
			bb.Size = UDim2.fromOffset(60, 20)
			bb.AlwaysOnTop = true
			bb.StudsOffset = Vector3.new(0, 3, 0)
			local t = Instance.new("TextLabel")
			t.Size = UDim2.fromScale(1, 1)
			t.BackgroundTransparency = 1
			t.Text = "BALL"
			t.TextColor3 = BALL_C
			t.TextStrokeTransparency = 0
			t.Font = Enum.Font.GothamBold
			t.TextScaled = true
			t.Parent = bb
			bb.Parent = folder
			S.ballBB = bb
		end
		bb.Adornee = vb
		bb.Enabled = true
	elseif bb then
		bb.Enabled = false
	end

	local function drawFinished(id, pts, from, color)
		local out, at, mc = finishPath(pts, from)
		drawPath(id, out, color, at, mc)
	end

	if cfg.aimEsp and h and h ~= me and h:FindFirstChild("state") and hrp(h) and (cfg.aimEspTeam or not sameTeam(me, h)) then
		local d = h.state.adjustedDirection.Value
		if d.Magnitude > 0.01 then
			drawFinished("aim", simulate(hrp(h).Position, d.Unit, 95, nil), hrp(h).Position, sameTeam(me, h) and TEAM_C or ENEMY_C)
		end
	else
		hidePath("aim")
	end

	local cb = ballCF()
	if cfg.ballPath and cb and not h and cb:FindFirstChild("velocity") then
		drawFinished("ball", simulateBall(cb.Value.Position, cb.velocity.Value, 2), cb.Value.Position, BALL_C)
	else
		hidePath("ball")
	end

	local i = getInst()
	if i and i.kickactived then chargeStart = chargeStart or os.clock() else chargeStart = nil end
	local r = hrp(me)
	local show = r and me and (cfg.predAlways or AU.checkball(me))
	local look = r and r.CFrame.LookVector
	if cfg.predKick and show then
		local mv = r.CFrame:VectorToObjectSpace(me.Humanoid.MoveDirection)
		local curve = math.round(mv.X) == -1 and "left" or (math.round(mv.X) == 1 and true or nil)
		local dir = Vector3.new(look.X, math.clamp(Cam.CFrame.LookVector.Y, -1, 1), look.Z).Unit
		drawFinished("me", simulate(r.Position, dir, livePower(), toServerCurve(curve)), r.Position, Color3.fromRGB(120, 255, 120))
	else
		hidePath("me")
	end

	local style = i and i.style or ""
	local skillName = cfg.predSkillName
	if skillName == "Auto" then skillName = styleShots[style] and styleShots[style].skill end
	local pathAt, pmin, pmax = nil, 0, 0
	if skillName then pathAt, pmin, pmax = skillPathFor(style, skillName) end
	if cfg.predSkill and show and pathAt then
		local pitch = math.deg(math.asin(math.clamp(Cam.CFrame.LookVector.Y, -1, 1)))
		local o, world = yawCF(r.Position, headingOf(look)), {}
		if pmin ~= pmax then pitch += pitchBias(style) end
		for k, l in ipairs(pathAt(math.clamp(pitch, pmin, pmax))) do world[k] = o:PointToWorldSpace(l) end
		drawFinished("skill", world, r.Position, Color3.fromRGB(200, 120, 255))
	else
		hidePath("skill")
	end

	if cfg.predAim and show then
		if os.clock() - (S.lastAimSolve or 0) > 0.2 then
			S.lastAimSolve = os.clock()
			local sol = solveKickBest(r.Position, livePower())
			if sol then drawFinished("aimk", sol.pts, r.Position, Color3.fromRGB(255, 200, 40)) else hidePath("aimk") end
			local sol2 = pathAt and solvePathBest(pathAt, pmin, pmax, r.Position)
			if sol2 then drawFinished("aims", sol2.pts, r.Position, Color3.fromRGB(255, 140, 40)) else hidePath("aims") end
		end
	else
		hidePath("aimk")
		hidePath("aims")
	end
end

local function recordLaunch(p)
	local r = hrp()
	if not r then return end
	local origin = yawCF(r.Position, headingOf(r.CFrame.LookVector))
	local dy = Cam.CFrame.LookVector.Y
	local pts, t0 = {}, os.clock()
	while os.clock() - t0 < 2.5 and alive() do
		local cb = ballCF()
		if holder() ~= nil and os.clock() - t0 > 0.1 then break end
		if cb then
			local l = origin:PointToObjectSpace(cb.Value.Position)
			table.insert(pts, { math.floor(l.X * 100) / 100, math.floor(l.Y * 100) / 100, math.floor(l.Z * 100) / 100 })
		end
		task.wait(0.03)
	end
	if #pts >= 6 then
		templates[p.key] = { pts = pts, dy = dy }
		saveTemplates()
		if S.lib then S.lib:create_notification({ name = "Recorded shot path: " .. p.key, duration = 3 }) end
	end
end

S.calibLog = {}
local function calibrateKick(p)
	local samples, t0 = {}, os.clock()
	while os.clock() - t0 < 1 and alive() do
		local cb = ballCF()
		if holder() ~= nil and #samples > 0 then break end
		if cb then samples[#samples + 1] = cb.Value.Position end
		task.wait(0.03)
	end
	if #samples < 8 then return end
	local f = Vector3.new(p.dir.X, 0, p.dir.Z).Unit
	local rt = f:Cross(Vector3.new(0, 1, 0))
	local o = samples[1]
	local D = (samples[#samples] - o):Dot(f)
	local function latAt(list)
		local origin = vpos(list[1])
		for k = 2, #list do
			local a, b = vpos(list[k - 1]), vpos(list[k])
			local da, db = (a - origin):Dot(f), (b - origin):Dot(f)
			if db >= D then
				local q = a:Lerp(b, (D - da) / math.max(db - da, 1e-3))
				return (q - origin):Dot(rt), q.Y - origin.Y
			end
		end
	end
	local la, ha = latAt(samples)
	local sc = p.curve or nil
	local ln, hn = latAt(simulate(p.pos, p.dir, p.power, sc, 2))
	local lm = sc and latAt(simulate(p.pos, p.dir, p.power, mirrorCurve(sc), 2))
	local entry = string.format("curve=%s D=%.0f actual=%.1f/%.1f sim=%s/%s mirror=%s", tostring(p.curve), D, la or 0, ha or 0,
		ln and string.format("%.1f", ln) or "-", hn and string.format("%.1f", hn) or "-", lm and string.format("%.1f", lm) or "-")
	table.insert(S.calibLog, entry)
	if sc and la and ln and lm and math.abs(ln - lm) > 1.5 then
		local flip = math.abs(lm - la) < math.abs(ln - la)
		if flip ~= calib.flip then
			calib.flip = flip
			pcall(writefile, CALIB_FILE, HttpService:JSONEncode(calib))
			if S.lib then S.lib:create_notification({ name = "Curve direction calibrated (" .. (flip and "mirrored" or "normal") .. ")", duration = 3 }) end
		end
	end
end

local function calibrateHeight(p)
	local shot = styleShots[p.style]
	local r = hrp()
	if not (shot and shot.skill == p.name and r and not templates[p.style .. "/" .. p.name]) then return end
	local origin, D, H, t0 = r.Position, 0, 0, os.clock()
	while os.clock() - t0 < 1.5 and alive() do
		local cb = ballCF()
		if holder() ~= nil and D > 0 then break end
		if cb then
			local d = cb.Value.Position - origin
			local flat = Vector3.new(d.X, 0, d.Z).Magnitude
			if flat > D then D, H = flat, d.Y end
		end
		task.wait(0.03)
	end
	if D < 40 then return end
	local real = matchPitch(shot, D, H)
	if not real then return end
	local sent = math.deg(math.asin(math.clamp(p.dy, -1, 1)))
	sent = math.clamp(sent, shot.anchors[1].pitch, shot.anchors[#shot.anchors].pitch)
	local offset = math.clamp(real - sent, -20, 20)
	calib.pitch = calib.pitch or {}
	local old = calib.pitch[p.style]
	calib.pitch[p.style] = old and (old + offset) / 2 or offset
	pcall(writefile, CALIB_FILE, HttpService:JSONEncode(calib))
	table.insert(S.calibLog, string.format("height %s D=%.0f H=%.1f sent=%.1f real=%.1f", p.style, D, H, sent, real))
end

local lastHolder
local function watchLaunch()
	local h = holder()
	if pending and os.clock() - pending.t > 4 then pending = nil end
	if pending and lastHolder == char() and h ~= char() and ballCF() then
		local p = pending
		pending = nil
		if override then override.untilT = os.clock() + 0.05 end
		if cfg.recordShots then task.spawn(recordLaunch, p) end
		if p.name == "kick" and p.dir then task.spawn(calibrateKick, p) end
		if p.dy and cfg.heightLearn then task.spawn(calibrateHeight, p) end
	end
	lastHolder = h
end

task.spawn(function()
	while alive() do
		local r = hrp()
		if cfg.silentAim and r and char() and AU.checkball(char()) then
			local power = cfg.fullPower and 95 or livePower()
			local ok, sol = pcall(solveKickBest, r.Position, power, true, true)
			S.kickCache = ok and { t = os.clock(), pos = r.Position, power = power, sol = sol } or nil
			task.wait(0.1)
		else
			S.kickCache = nil
			task.wait(0.25)
		end
	end
end)

local lastTackle, lastParry = 0, 0
local function autoTackle()
	local me, r = char(), hrp()
	local h = holder()
	if not (me and r and h and h ~= me and inGame(me)) or sameTeam(me, h) then return end
	local hr = hrp(h)
	if not hr or (hr.Position - r.Position).Magnitude > cfg.tackleRange then return end
	if os.clock() - lastTackle < 0.8 then return end
	local i = getInst()
	if not i or i.is_volley or AU.checkGK(me) then return end
	lastTackle = os.clock()
	r.CFrame = CFrame.lookAt(r.Position, Vector3.new(hr.Position.X, r.Position.Y, hr.Position.Z))
	i:senduse({ "tackle" })
end

local function autoParry()
	local me, r = char(), hrp()
	if not (me and r) then return end
	local hum = me:FindFirstChildOfClass("Humanoid")
	if not hum or hum.FloorMaterial ~= Enum.Material.Air then return end
	if holder() ~= nil or AU.checkball(me) then return end
	local cb = ballCF()
	if not (cb and cb:FindFirstChild("velocity")) then return end
	local vb = visualBall()
	local pos, vel = vb and vb.Position or cb.Value.Position, cb.velocity.Value
	local function segDist(a, b)
		local v = b - a
		local t = v:Dot(v) > 1e-6 and math.clamp((r.Position - a):Dot(v) / v:Dot(v), 0, 1) or 0
		return (a + v * t - r.Position).Magnitude
	end
	local near = (pos - r.Position).Magnitude <= cfg.parryRange or segDist(pos, pos + vel * cfg.parryWindow) <= cfg.parryRange
	if not near then
		local pts = simulateBall(pos, vel, cfg.parryWindow)
		local prev = pos
		for _, p in ipairs(pts) do
			if segDist(prev, p.Position) <= cfg.parryRange then near = true break end
			prev = p.Position
		end
	end
	if not near then return end
	if cfg.parryMagnet and (pos - r.Position).Magnitude <= cfg.magnetRadius then pcall(P.bytenet_findBall.send) end
	if os.clock() - lastParry < 0.4 then return end
	local i = getInst()
	if not i or i.is_volley then return end
	lastParry = os.clock()
	task.spawn(function() pcall(i.Volley, i) end)
end

table.insert(S.conns, RunService.Heartbeat:Connect(function()
	if not alive() then return end
	pcall(watchLaunch)
	if cfg.autoTackle then pcall(autoTackle) end
	if cfg.autoParry then pcall(autoParry) end
	if override and os.clock() < override.untilT then
		local r = hrp()
		if r then r.CFrame = yawCF(r.Position, override.heading) end
	end
	if cfg.speedOn then
		local hum = char() and char():FindFirstChildOfClass("Humanoid")
		if hum and hum.WalkSpeed < cfg.speed then hum.WalkSpeed = cfg.speed end
	end
end))

task.spawn(function()
	while alive() do
		pcall(visuals)
		task.wait(1 / 30)
	end
end)

local function rawUse(a) local i = getInst() if i then oldSend(i, a) end end
local function hasBall() return char() and AU.checkball(char()) end
cfg.magnetRadius = 12
cfg.counterRange = 40
cfg.counterMove = "skill1"
cfg.antiDribbleMove = "tackle"
cfg.activateMove = 1
cfg.activateDist = 10
cfg.trapDist = 50
cfg.trapSpeed = 50
cfg.disconnectLimit = 1
cfg.goalTarget = 0
cfg.autoRole = "Off"
cfg.pingMs = 20
cfg.airKey = Enum.KeyCode.LeftAlt
cfg.airPower = 10
cfg.airLift = 0.35
cfg.airRate = 0.3
cfg.skillSpot = "Top Corner"
cfg.activateHeight = 0

local function setGoalCollide(on)
	local m = workspace:FindFirstChild("map")
	if not m then return end
	local gb = m:FindFirstChild("gkbarriar")
	for _, p in ipairs({ gb and gb:FindFirstChild("A"), gb and gb:FindFirstChild("B"), gb and gb:FindFirstChild("Abarriar"), gb and gb:FindFirstChild("Bbarriar"), m:FindFirstChild("Agoal"), m:FindFirstChild("Bgoal") }) do
		if p and p:IsA("BasePart") then p.CanCollide = on end
	end
end

local function stealStep()
	local r = hrp()
	if not r then return end
	local h = holder()
	if h and h ~= char() and hrp(h) then
		r.CFrame = hrp(h).CFrame
		rawUse({ "tackle" })
	else
		local cb = ballCF()
		if cb then r.CFrame = CFrame.new(cb.Value.Position) pcall(P.bytenet_findBall.send) end
	end
end

local stealing = false
local function stealBall(returnAfter)
	if stealing then stealing = false return end
	stealing = true
	task.spawn(function()
		local r = hrp()
		local orig = r and r.CFrame
		local t0 = os.clock()
		while stealing and alive() and not hasBall() and os.clock() - t0 < 10 do
			pcall(stealStep)
			task.wait(0.05)
		end
		if returnAfter and orig and hasBall() and hrp() then hrp().CFrame = orig end
		stealing = false
	end)
end

local function autoGoalStep()
	if not inGame(char()) then return end
	setGoalCollide(false)
	if not hasBall() then stealStep() return end
	local g, r = enemyGoal(), hrp()
	if g and r then
		r.CFrame = g.CFrame
		task.wait(0.185)
		rawUse({ "kick", 20, false, Vector3.new(0, 1, 0) })
		task.wait(0.3)
	end
end

local flowRunning = false
local function getFlow()
	if flowRunning then flowRunning = false return end
	local r = hrp()
	local st = char() and char():FindFirstChild("state")
	if not (r and st) then return end
	flowRunning = true
	task.spawn(function()
		local orig = r.CFrame
		local pad = Instance.new("Part")
		pad.Size, pad.Anchored, pad.Position, pad.Parent = Vector3.new(30, 1, 30), true, Vector3.new(100, 1000, 100), folder
		r.CFrame = pad.CFrame + Vector3.new(0, 5, 0)
		task.wait(0.67)
		while flowRunning and alive() and st.flow.Value < 100 do
			rawUse({ "kick", 1, false, Vector3.new(0, 1, 0) })
			task.wait(0.01)
		end
		task.wait(0.9)
		if hrp() then hrp().CFrame = orig end
		pad:Destroy()
		flowRunning = false
	end)
end

local STEAL_ANIMS = {}
for _, id in ipairs({ "109744655458082", "113088324958896", "96801747244950", "130345228612384", "82417661349987" }) do STEAL_ANIMS["rbxassetid://" .. id] = true end
local WHIFF_ANIM = "rbxassetid://87049473772388"

local function playing(c, set)
	local an = c:FindFirstChildOfClass("Humanoid") and c.Humanoid:FindFirstChildOfClass("Animator")
	if not an then return false end
	for _, t in ipairs(an:GetPlayingAnimationTracks()) do
		if t.Animation and set(t.Animation.AnimationId) then return true end
	end
	return false
end

local function closestTeammateToCursor()
	local mp, best, bd = UIS:GetMouseLocation(), nil, math.huge
	for _, c in ipairs(workspace.characters:GetChildren()) do
		local r = hrp(c)
		if c ~= char() and r and sameTeam(char(), c) then
			local sp, on = Cam:WorldToViewportPoint(r.Position)
			local d = (Vector2.new(sp.X, sp.Y) - mp).Magnitude
			if on and d < bd then best, bd = c, d end
		end
	end
	return best
end

local DRIBBLE_ANIMS = {}
for _, a in ipairs(RS:GetDescendants()) do
	if a:IsA("Animation") then
		local p = a:GetFullName():lower()
		if (p:find("dribbl") or p:find("nutmeg")) and not (p:find("victim") or p:find("cam") or p:find("ballanim") or p:find("offball") or p:find("emotewiki")) then
			DRIBBLE_ANIMS[a.AnimationId] = true
		end
	end
end

local counterCd = {}
local function nearEnemyPlaying(set, range)
	local me, r = char(), hrp()
	for _, c in ipairs(workspace.characters:GetChildren()) do
		local tr = hrp(c)
		if c ~= me and tr and not sameTeam(me, c) and (tr.Position - r.Position).Magnitude <= range and os.clock() - (counterCd[c] or 0) >= 0.4 then
			if playing(c, function(id) return set[id] end) then
				counterCd[c] = os.clock()
				return c, tr
			end
		end
	end
end
local function useMove(mv)
	if mv == "dribble" then rawUse({ "dribble", false })
	elseif mv == "tackle" then rawUse({ "tackle" })
	elseif cfg.counterPass then rawUse({ mv, closestTeammateToCursor() })
	else rawUse({ mv }) end
end
local function autoCounter()
	if not (char() and hrp() and hasBall()) then return end
	if not (cfg.autoDribble or cfg.autoCounter) then return end
	if nearEnemyPlaying(STEAL_ANIMS, cfg.counterRange) then
		if cfg.autoDribble then useMove("dribble") end
		if cfg.autoCounter then useMove(cfg.counterMove) end
	end
end
local function antiDribble()
	local r = hrp()
	if not (char() and r) or hasBall() then return end
	local h = holder()
	if not h or h == char() or sameTeam(char(), h) or not hrp(h) then return end
	if (hrp(h).Position - r.Position).Magnitude > cfg.counterRange then return end
	if playing(h, function(id) return DRIBBLE_ANIMS[id] end) and os.clock() - (counterCd[h] or 0) >= 0.4 then
		counterCd[h] = os.clock()
		local tp = hrp(h).Position
		r.CFrame = CFrame.lookAt(r.Position, Vector3.new(tp.X, r.Position.Y, tp.Z))
		useMove(cfg.antiDribbleMove)
	end
end

local whiffCd = {}
local function autoWhiffSteal()
	local me, r = char(), hrp()
	if not (me and r) or hasBall() then return end
	for _, c in ipairs(workspace.characters:GetChildren()) do
		local tr = hrp(c)
		if c ~= me and tr and not sameTeam(me, c) and (tr.Position - r.Position).Magnitude <= 30 and os.clock() - (whiffCd[c] or 0) > 0.6 then
			if playing(c, function(id) return id == WHIFF_ANIM end) then
				whiffCd[c] = os.clock()
				r.CFrame = CFrame.lookAt(r.Position, Vector3.new(tr.Position.X, r.Position.Y, tr.Position.Z))
				rawUse({ "tackle" })
				return
			end
		end
	end
end

local oldCheckGK = AU.checkGK
AU.checkGK = function(c, ...)
	if cfg.gkAnywhere and alive() and c == char() then return true end
	return oldCheckGK(c, ...)
end

local PASS_KEYS = { [Enum.KeyCode.One] = "skill1", [Enum.KeyCode.Two] = "skill2", [Enum.KeyCode.Three] = "skill3", [Enum.KeyCode.Four] = "skill4" }
table.insert(S.conns, UIS.InputBegan:Connect(function(input, gp)
	if gp or not alive() then return end
	if cfg.infPass and PASS_KEYS[input.KeyCode] and hasBall() then
		local t = closestTeammateToCursor()
		if t then rawUse({ PASS_KEYS[input.KeyCode], t }) end
	end
end))
local lastAir, lastRegrab = 0, 0
local function airDribble()
	local r = hrp()
	if not (r and UIS:IsKeyDown(cfg.airKey)) or UIS:GetFocusedTextBox() then return end
	if hasBall() then
		if os.clock() - lastAir < cfg.airRate then return end
		lastAir = os.clock()
		local hum = char():FindFirstChildOfClass("Humanoid")
		local f = hum and hum.MoveDirection.Magnitude > 0.1 and hum.MoveDirection or r.CFrame.LookVector
		f = Vector3.new(f.X, 0, f.Z).Unit
		rawUse({ "kick", cfg.airPower, false, (f + Vector3.new(0, cfg.airLift, 0)).Unit })
	elseif holder() == nil and os.clock() - lastRegrab > 0.05 then
		local vb = visualBall()
		if vb and (vb.Position - r.Position).Magnitude <= cfg.magnetRadius then
			lastRegrab = os.clock()
			pcall(P.bytenet_findBall.send)
		end
	end
end

local lastRole = 0
local function autoRole()
	if inGame(char()) or os.clock() - lastRole < 2 then return end
	lastRole = os.clock()
	local idx = cfg.autoRole == "CF" and 1 or 5
	pcall(P.bytenet_selectRole.send, { index = idx, t = "A" })
	pcall(P.bytenet_selectRole.send, { index = idx, t = "B" })
end

table.insert(S.conns, LP.Idled:Connect(function()
	if cfg.antiAfk and alive() then
		local vu = game:GetService("VirtualUser")
		vu:CaptureController()
		vu:ClickButton2(Vector2.new())
	end
end))

local function setDubs(on)
	local s = LP:FindFirstChild("setting")
	for _, c in ipairs(s and s:GetChildren() or {}) do
		if c.Name:lower():sub(1, 3) == "dub" and c:IsA("BoolValue") then c.Value = on end
	end
end

local dots = {}
local function iframeDots()
	for _, c in ipairs(workspace.characters:GetChildren()) do
		local r, st = hrp(c), c:FindFirstChild("state")
		if r and st and st:FindFirstChild("iframe") then
			local bb = dots[c]
			if not bb or not bb.Parent then
				bb = Instance.new("BillboardGui")
				bb.Size, bb.StudsOffset, bb.AlwaysOnTop = UDim2.fromOffset(10, 10), Vector3.new(0, 3.5, 0), true
				local f = Instance.new("Frame")
				f.Size, f.BorderSizePixel = UDim2.fromScale(1, 1), 0
				Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
				f.Parent = bb
				bb.Parent = folder
				dots[c] = bb
			end
			bb.Adornee = r
			bb.Enabled = cfg.iframeEsp
			bb.Frame.BackgroundColor3 = st.iframe.Value and Color3.fromRGB(255, 60, 60) or Color3.fromRGB(60, 255, 90)
		end
	end
	for c, bb in pairs(dots) do
		if not c.Parent then bb:Destroy() dots[c] = nil end
	end
end

local gameShared = (getrenv and getrenv().shared) or shared
local function fakePing()
	gameShared.ping = cfg.pingMs / 1000
	local eh = LP.PlayerGui:FindFirstChild("ExtraHud")
	local fc = eh and eh:FindFirstChild("FPSCounter")
	if fc then fc.Text = tostring(math.floor(cfg.pingMs)) end
end

local lastActivate = 0
local function autoActivate()
	if not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) or os.clock() - lastActivate < 0.2 then return end
	local vb, r = visualBall(), hrp()
	if vb and r and (vb.Position - r.Position).Magnitude <= cfg.activateDist and vb.Position.Y - (r.Position.Y - 2) >= cfg.activateHeight then
		lastActivate = os.clock()
		rawUse({ "skill" .. cfg.activateMove })
	end
end

local lastMagnet = 0
local function magnet()
	if hasBall() or os.clock() - lastMagnet < 0.05 then return end
	local cb, r = ballCF(), hrp()
	if not (cb and r) or holder() ~= nil then return end
	local hold = cfg.magnetM2 and UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	if hold or (cfg.magnet and (cb.Value.Position - r.Position).Magnitude <= cfg.magnetRadius) then
		lastMagnet = os.clock()
		pcall(P.bytenet_findBall.send)
	end
end

local DASHES = {
	{ "Tackle", { "109744655458082" }, 0, 0.4, 75 },
	{ "Rush", { "79394729551302" }, 0.15, 0.4, 75 },
	{ "GK Front Dive", { "90537955276413" }, 0.05, 0.55, 75 },
	{ "Naruhaya (Isagi)", { "82240286756891" }, 0.33, 0.45, 200 },
	{ "Raumdeuter (NEL Isagi)", { "81582265162782" }, 0.1, 0.55, 200 },
	{ "Draconic Rush (Shidou)", { "95359966795185" }, 0.175, 0.625, 200 },
	{ "Step Overs (Bachira)", { "84063609284472" }, 1.275, 0.15, 200 },
	{ "Off The Ball (Kaiser)", { "110660551661470" }, 0.15, 0.55, 200 },
	{ "Occlusion Break (Rin)", { "116181317759538" }, 0.2, 1, 200 },
	{ "Diving Header (Gagamaru)", { "91506202951715" }, 0.05, 0.35, 125 },
	{ "Reflex Tackle (Aiku)", { "113088324958896" }, 0, 0.2, 125 },
	{ "Speed Dribble (Yukimiya)", { "70397727954557", "131196726012273" }, 0.2, 1.15, 200 },
	{ "Cut In (Yukimiya)", { "133384553147918", "128936529440509" }, 0.2, 1, 200 },
	{ "Hero's Instinct (Kunigami)", { "82417661349987" }, 0.33, 1.25, 300 },
	{ "Close Quarter (Kurona)", { "94171465685487" }, 0.18, 2.25, 250 },
	{ "Zombie Dribble (Lorenzo)", { "102294508090597" }, 0.15, 1.7, 250 },
	{ "King's Path (Barou)", { "73560885704292" }, 0.4, 1.175, 750 },
	{ "Mach Cut-In (Chigiri)", { "133945265328817", "88448030655006" }, 0.625, 0.15, 200 },
	{ "Golden Zone (Chigiri)", { "132426354821688" }, 0.15, 2, 400, "ball" },
	{ "Drag Scissors (Yukimiya)", { "71217538180364", "87853371514282" }, 0.2, 1, 100 },
	{ "Razor Break (Yukimiya)", { "131681055843039", "114963791456755", "115966658644919", "122404546980503", "70754845580062", "128061536134952", "71501932579824", "96632954418440" }, 0.1, 0.35, 35, "dir" },
	{ "Speedy Turn (Kurona)", { "109145068926350" }, 0.05, 0.7, 250 },
	{ "Fetch (Kurona)", { "110734304480469" }, 0.125, 0.525, 100 },
	{ "Go-Go! (Kurona)", { "111297568709238" }, 0.55, 0.35, 100 },
	{ "Guard Dog (Kurona)", { "111439544531399" }, 0.1, 0.35, 100 },
	{ "Beautiful Destruction (Sae)", { "132788854309681", "138985718053619" }, 0, 0.3, 33 },
	{ "Beautiful Destruction Side (Sae)", { "77926234700416" }, 0.85, 0.2, 25 },
	{ "Nutmeg Reflex (Sae)", { "73266865968554" }, 0.05, 0.25, 50 },
	{ "Glacial Cut (Hiori)", { "116769918041530" }, 0.425, 0.5, 175 },
	{ "Control Ground (Nagi)", { "77370115011368" }, 0.1, 0.3, 30 },
	{ "Corvine (Karasu)", { "79459013513539" }, 1.1, 0.4, 100 },
	{ "Silent Steal (Karasu)", { "89782964116671" }, 0.1, 0.55, 125 },
	{ "Kusarigama (Otoya)", { "84772583028665" }, 0, 0.55, 75 },
	{ "Shadow Step (Otoya)", { "133810381664491", "139230259021390" }, 0, 0.3, 50 },
	{ "Twin Steps (Reo)", { "106299517516303" }, 1.75, 0.15, 75 },
	{ "DEVOUR (Barou)", { "117921992582675" }, 0.2, 0, 500, "track" },
}
local RAZOR_DIR = {
	["131681055843039"] = Vector3.new(0, 0, 1), ["114963791456755"] = Vector3.new(-1, 0, 0), ["115966658644919"] = Vector3.new(1, 0, 0),
	["122404546980503"] = Vector3.new(0, 0, -1), ["70754845580062"] = Vector3.new(1, 0, -1).Unit, ["128061536134952"] = Vector3.new(-1, 0, -1).Unit,
	["71501932579824"] = Vector3.new(1, 0, 1).Unit, ["96632954418440"] = Vector3.new(-1, 0, 1).Unit,
}
local dashById = {}
for _, d in ipairs(DASHES) do
	cfg["dist_" .. d[1]] = 0
	for _, id in ipairs(d[2]) do dashById["rbxassetid://" .. id] = d end
end

local TRAP_ANIMS = {}
for _, id in ipairs({ "73387016994281", "101043441232233", "96593185131882", "116422938520670", "90734196141468", "85349589701503", "120351399679118" }) do TRAP_ANIMS["rbxassetid://" .. id] = true end

local function onAnim(track)
	local id = track.Animation and track.Animation.AnimationId
	if not id or not alive() then return end
	local d = dashById[id]
	local dist = d and cfg["dist_" .. d[1]] or 0
	if d and dist > 0 and (d[6] ~= "ball" or hasBall()) then
		local localDir = d[6] == "dir" and RAZOR_DIR[id:match("%d+$")] or Vector3.new(0, 0, 1)
		task.delay(d[3], function()
			local r = hrp()
			if not r then return end
			local speed, left = d[6] == "track" and 150 or dist / d[4], dist
			local conn
			conn = RunService.Heartbeat:Connect(function(dt)
				if not r.Parent or left <= 0 or not alive() or (d[6] == "track" and not track.IsPlaying) then conn:Disconnect() return end
				local step = math.min(speed * dt, left)
				local look = r.CFrame.LookVector
				local f = Vector3.new(look.X, 0, look.Z).Unit
				local rt = f:Cross(Vector3.new(0, 1, 0))
				local dir = f * localDir.Z + rt * localDir.X
				r.CFrame = CFrame.new(r.Position + dir * step) * r.CFrame.Rotation
				left -= step
			end)
		end)
	end
	if TRAP_ANIMS[id] and cfg.trapHelper then
		task.delay(0.05, function()
			local r = hrp()
			local conn
			conn = RunService.Heartbeat:Connect(function(dt)
				local vb = visualBall()
				if not (r and r.Parent and vb and track.IsPlaying and alive()) then conn:Disconnect() return end
				local dir = (vb.Position - Vector3.new(0, 3, 0)) - r.Position
				if dir.Magnitude > cfg.trapDist or dir.Magnitude < 0.5 then conn:Disconnect() return end
				local np = r.Position + dir.Unit * math.min(cfg.trapSpeed * dt, dir.Magnitude)
				r.CFrame = CFrame.lookAt(np, Vector3.new(vb.Position.X, np.Y, vb.Position.Z))
			end)
		end)
	end
end
local function bindAnims(c)
	local hum = c and c:WaitForChild("Humanoid", 5)
	local an = hum and hum:WaitForChild("Animator", 5)
	if an then table.insert(S.conns, an.AnimationPlayed:Connect(onAnim)) end
end
task.spawn(bindAnims, char())
table.insert(S.conns, LP.CharacterAdded:Connect(bindAnims))

local goalStart
table.insert(S.conns, RunService.Heartbeat:Connect(function()
	if not alive() then return end
	if cfg.magnet or cfg.magnetM2 then pcall(magnet) end
	if cfg.autoCounter or cfg.autoDribble then pcall(autoCounter) end
	if cfg.antiDribble then pcall(antiDribble) end
	if cfg.whiffSteal then pcall(autoWhiffSteal) end
	if cfg.airDribble then pcall(airDribble) end
	if cfg.autoRole ~= "Off" then pcall(autoRole) end
	if cfg.iframeEsp or next(dots) then pcall(iframeDots) end
	if cfg.fakePing then pcall(fakePing) end
	if cfg.autoActivate then pcall(autoActivate) end
	if cfg.noGoalCollide then pcall(setGoalCollide, false) end
	if cfg.instantDc and #Players:GetPlayers() > cfg.disconnectLimit then LP:Kick("Instant Disconnect triggered.") end
end))
task.spawn(function()
	while alive() do
		if cfg.autoGoal then
			local ls = LP:FindFirstChild("leaderstats")
			local goalsNow = ls and ls:FindFirstChild("goals") and ls.goals.Value or 0
			goalStart = goalStart or goalsNow
			if cfg.goalTarget > 0 and goalsNow - goalStart >= cfg.goalTarget then
				cfg.autoGoal = false
				if S.lib then S.lib:create_notification({ name = "Auto Goal: target reached", duration = 3 }) end
			else
				pcall(autoGoalStep)
			end
		else
			goalStart = nil
		end
		task.wait(0.05)
	end
end)

local TELEPORTS = {
	{ "Spawn Area", CFrame.new(-269, 4, -1599) }, { "Middle Field", CFrame.new(-540, 3, 1274) },
	{ "Reporter Area", CFrame.new(-6, 2, 3237) }, { "Goal Box (A)", CFrame.new(-537, 3, 1575) }, { "Goal Box (B)", CFrame.new(-534, 3, 974) },
}
local EMOTES = {
	{ "Toosie Slide", "95959941666543", "1845341094" }, { "Sae Pose", "136812327261825", "1843404009" },
	{ "Assumptions", "108778663919542", "137023124734348", 0.17 }, { "Akuma Taunt", "111005363990501", "133370927301258" },
	{ "Cartoon Fall", "98064370044269", "8663054927" }, { "Spit", "97257010665720", "18111052648" },
}
local emoteTrack, emoteSound
local function stopEmote()
	if emoteTrack then pcall(function() emoteTrack:Stop() end) emoteTrack = nil end
	if emoteSound then emoteSound:Destroy() emoteSound = nil end
end
local function playEmote(e)
	stopEmote()
	local an = char() and char():FindFirstChildOfClass("Humanoid") and char().Humanoid:FindFirstChildOfClass("Animator")
	if not an then return end
	local a = Instance.new("Animation")
	a.AnimationId = "rbxassetid://" .. e[2]
	emoteTrack = an:LoadAnimation(a)
	emoteTrack:Play()
	emoteSound = Instance.new("Sound")
	emoteSound.SoundId = "rbxassetid://" .. e[3]
	emoteSound.PlaybackSpeed = e[4] or 1
	emoteSound.Parent = folder
	emoteSound:Play()
end

local SETTINGS_FILE = "azurelatch_settings.json"
local function encodeCfg()
	local out = {}
	for k, v in pairs(cfg) do
		if typeof(v) == "EnumItem" then out[k] = "KeyCode." .. v.Name
		elseif type(v) == "boolean" or type(v) == "number" or type(v) == "string" then out[k] = v end
	end
	return HttpService:JSONEncode(out)
end
pcall(function()
	if not isfile(SETTINGS_FILE) then return end
	for k, v in pairs(HttpService:JSONDecode(readfile(SETTINGS_FILE))) do
		if type(v) == "string" and v:sub(1, 8) == "KeyCode." then
			local ok, kc = pcall(function() return Enum.KeyCode[v:sub(9)] end)
			if ok and kc then cfg[k] = kc end
		elseif cfg[k] == nil or type(cfg[k]) == type(v) then
			cfg[k] = v
		end
	end
end)
local lastSaved = encodeCfg()
task.spawn(function()
	while alive() do
		task.wait(1)
		if alive() and not S.unloading then
			local s = encodeCfg()
			if s ~= lastSaved then
				lastSaved = s
				pcall(writefile, SETTINGS_FILE, s)
			end
		end
	end
end)
if cfg.dubs then task.defer(setDubs, true) end

local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local function toggle(sec, name, key)
	cfg[key] = cfg[key] == true
	return sec:Toggle({ name = name, default = cfg[key], Callback = function(v) cfg[key] = v end })
end
local function slider(sec, name, key, min, max, dec)
	return sec:Slider({ name = name, min = min, max = max, default = cfg[key], decimals = dec or 0, Callback = function(v) cfg[key] = v end })
end

local win = Library:window({ name = "Eze Hub" })

local shootTab = win:Tab({ name = "Shooting", icon = "lucide:target" })
local aim = shootTab:Section({ name = "Silent Aim", side = "left" })
toggle(aim, "Silent Aim (kick)", "silentAim")
toggle(aim, "Silent Aim (curve skills)", "skillAim")
toggle(aim, "Always Full Power", "fullPower")
aim:Dropdown({ name = "Kick Curve", items = { "Auto", "Left", "Right", "Straight" }, default = cfg.kickCurve, Callback = function(v) cfg.kickCurve = v end })
aim:Dropdown({ name = "Kick Aim Spot", items = { "Top Corner", "Low Corner" }, default = cfg.kickSpot, Callback = function(v) cfg.kickSpot = v end })
aim:Dropdown({ name = "Skill Aim Spot", items = { "Top Corner", "Low Corner" }, default = cfg.skillSpot, Callback = function(v) cfg.skillSpot = v end })
aim:Dropdown({ name = "Corner Side", items = { "Far Post", "Away From Keeper", "Left", "Right" }, default = cfg.cornerSide, Callback = function(v) cfg.cornerSide = v end })
slider(aim, "Post Margin", "aimMargin", 1, 15, 1)
slider(aim, "Crossbar Margin", "topMargin", 1, 8, 1)
slider(aim, "Low Shot Height", "aimHeight", 1, 10, 1)
toggle(aim, "Learn Curve Height (untested)", "heightLearn")
slider(aim, "Curve Height Fix (raise if too high)", "heightTrim", -15, 20, 1)
aim:Label({ name = "Auto curve picks the bend that enters the goal straightest, and moves the aim inward until the shot fits past the posts." })
local pred = shootTab:Section({ name = "Shot Predictor (ESP)", side = "right" })
toggle(pred, "Kick Path (live power + A/D curve)", "predKick")
toggle(pred, "Curve Skill Path", "predSkill")
toggle(pred, "Silent Aim Path", "predAim")
toggle(pred, "Show Without Ball", "predAlways")
pred:Dropdown({ name = "Skill To Preview", items = { "Auto", "skill1", "skill2", "skill3", "skill4", "skill5", "Tspecialer" }, default = cfg.predSkillName, Callback = function(v) cfg.predSkillName = v end })
pred:Label({ name = "Green dot = goes in. Red dot = hits a player or obstacle. Auto = your style's curve shot." })
local rec = shootTab:Section({ name = "Skill Recorder", side = "right" })
toggle(rec, "Record Skill Paths", "recordShots")
rec:Label({ name = "For styles without built-in data: turn on, use the skill once. Saved per style and skill." })
rec:Button({ name = "Clear Recordings (this style)", Callback = function()
	local pre = (getInst() and inst.style or "?") .. "/"
	for k in pairs(templates) do if k:sub(1, #pre) == pre then templates[k] = nil end end
	saveTemplates()
	Library:create_notification({ name = "Cleared recordings for " .. pre, duration = 3 })
end })
local kicks = shootTab:Section({ name = "Kicks", side = "right" })
toggle(kicks, "Air Dribble (hold key)", "airDribble")
kicks:Keybind({ name = "Air Dribble Hold Key", default = cfg.airKey, Callback = function(k) cfg.airKey = k end })
slider(kicks, "Touch Power", "airPower", 2, 30, 0)
slider(kicks, "Touch Lift", "airLift", 0, 1.5, 2)
slider(kicks, "Touch Interval (s)", "airRate", 0.1, 1, 2)
kicks:Label({ name = "Small forward touches that keep the ball in the air; re-grabs it inside Magnet Radius." })
toggle(kicks, "Infinite Range Pass (keys 1-4)", "infPass")

local ballTab = win:Tab({ name = "Ball", icon = "lucide:circle-dot" })
local mag = ballTab:Section({ name = "Magnet", side = "left" })
toggle(mag, "Ball Magnet", "magnet")
toggle(mag, "Ball Magnet (hold Right Mouse)", "magnetM2")
slider(mag, "Magnet Radius", "magnetRadius", 5, 25, 1)
local act = ballTab:Section({ name = "Auto Activate", side = "left" })
toggle(act, "Auto Activate (hold Right Mouse)", "autoActivate")
slider(act, "Move Number", "activateMove", 1, 5, 0)
slider(act, "Ball Distance", "activateDist", 3, 70, 1)
slider(act, "Min Ball Height", "activateHeight", 0, 50, 1)
local blat = ballTab:Section({ name = "Blatant (teleports)", side = "right" })
blat:Button({ name = "Steal Ball (click again to stop)", Callback = function() stealBall(false) end })
blat:Button({ name = "Bring Ball (steal + return)", Callback = function() stealBall(true) end })
toggle(blat, "Auto Goal", "autoGoal")
slider(blat, "Stop After N Goals (0 = never)", "goalTarget", 0, 100, 0)
blat:Button({ name = "Get Flow (needs ball)", Callback = getFlow })
blat:Toggle({ name = "No Goal Box Collision", default = cfg.noGoalCollide == true, Callback = function(v) cfg.noGoalCollide = v if not v then pcall(setGoalCollide, true) end end })

local defTab = win:Tab({ name = "Defense", icon = "lucide:shield" })
local tk = defTab:Section({ name = "Tackle", side = "left" })
toggle(tk, "Auto Tackle", "autoTackle")
slider(tk, "Tackle Range", "tackleRange", 4, 25, 1)
toggle(tk, "Auto Steal On Whiffed Counter", "whiffSteal")
toggle(tk, "GK Anywhere (GK dashes)", "gkAnywhere")
local pr = defTab:Section({ name = "Parry", side = "right" })
toggle(pr, "Auto Parry (only in air)", "autoParry")
toggle(pr, "Magnet Grab While Parrying", "parryMagnet")
slider(pr, "Parry Range", "parryRange", 4, 30, 1)
slider(pr, "Parry Lead Time", "parryWindow", 0.1, 0.8, 2)
local ct = defTab:Section({ name = "Auto Dribble / Counter", side = "right" })
toggle(ct, "Auto Dribble (when they tackle you)", "autoDribble")
toggle(ct, "Auto Skill (when they tackle you)", "autoCounter")
ct:Dropdown({ name = "Skill On Their Tackle", items = { "skill1", "skill2", "skill3", "skill4", "skill5", "Tspecialer" }, default = cfg.counterMove, Callback = function(v) cfg.counterMove = v end })
toggle(ct, "Auto Counter (when they dribble you)", "antiDribble")
ct:Dropdown({ name = "Move On Their Dribble", items = { "tackle", "skill1", "skill2", "skill3", "skill4", "skill5", "Tspecialer" }, default = cfg.antiDribbleMove, Callback = function(v) cfg.antiDribbleMove = v end })
toggle(ct, "Pass Skills To Teammate At Cursor", "counterPass")
slider(ct, "Counter Range", "counterRange", 10, 75, 0)

local moveTab = win:Tab({ name = "Movement", icon = "lucide:move" })
local mvL = moveTab:Section({ name = "Player", side = "left" })
toggle(mvL, "No Cooldowns", "noCooldown")
toggle(mvL, "Speed / No Stun", "speedOn")
slider(mvL, "Walk Speed", "speed", 16, 60, 0)
toggle(mvL, "Trap Helper", "trapHelper")
slider(mvL, "Trap Max Distance", "trapDist", 20, 200, 0)
slider(mvL, "Trap Speed", "trapSpeed", 20, 1000, 0)
local mvR = moveTab:Section({ name = "Move Distance Buffs (0 = off)", side = "right" })
for _, d in ipairs(DASHES) do slider(mvR, d[1], "dist_" .. d[1], 0, d[5], 0) end

local visTab = win:Tab({ name = "Visuals", icon = "lucide:eye" })
local esp = visTab:Section({ name = "ESP", side = "left" })
toggle(esp, "Team Highlight", "teamEsp")
toggle(esp, "Ball ESP", "ballEsp")
toggle(esp, "Loose Ball Path", "ballPath")
toggle(esp, "I-Frame Indicator", "iframeEsp")
local aimEsp = visTab:Section({ name = "Aim ESP", side = "right" })
toggle(aimEsp, "Show Ball Carrier Aim", "aimEsp")
toggle(aimEsp, "Include Teammates", "aimEspTeam")

local miscTab = win:Tab({ name = "Misc", icon = "lucide:settings" })
local tp = miscTab:Section({ name = "Teleports", side = "left" })
for _, t in ipairs(TELEPORTS) do tp:Button({ name = t[1], Callback = function() if hrp() then hrp().CFrame = t[2] end end }) end
tp:Button({ name = "Semi-Private Server (11v11)", Callback = function() game:GetService("TeleportService"):Teleport(85946466968831, LP) end })
local emo = miscTab:Section({ name = "Emotes", side = "left" })
for _, e in ipairs(EMOTES) do emo:Button({ name = e[1], Callback = function() playEmote(e) end }) end
emo:Button({ name = "Stop Emote", Callback = stopEmote })
local other = miscTab:Section({ name = "Other", side = "right" })
other:Dropdown({ name = "Auto Pick Role", items = { "Off", "CF", "GK" }, default = cfg.autoRole, Callback = function(v) cfg.autoRole = v end })
toggle(other, "Anti AFK", "antiAfk")
other:Toggle({ name = "All Dub Voicelines", default = cfg.dubs == true, Callback = function(v) cfg.dubs = v pcall(setDubs, v) end })
toggle(other, "Fake Ping", "fakePing")
slider(other, "Fake Ping (ms)", "pingMs", 0, 9999, 0)
other:Textbox({ name = "Exact Fake Ping", placeholder = "Type a ping in ms, e.g. 1337", Callback = function(t)
	local n = tonumber(t)
	if n then cfg.pingMs = math.max(0, n) end
end })
toggle(other, "Instant Disconnect", "instantDc")
slider(other, "Disconnect Above N Players", "disconnectLimit", 1, 20, 0)
local hub = miscTab:Section({ name = "Hub", side = "right" })
hub:Button({ name = "Unload Hub", Callback = function() S.Unload() end })
hub:Label({ name = "v" .. VERSION .. " - RightControl toggles the UI." })
hub:Label({ name = "Keybinds: click the small box next to any toggle, then press a key. Backspace clears it." })

function S.Unload()
	S.unloading = true
	for k, v in pairs(cfg) do if type(v) == "boolean" then cfg[k] = false end end
	cfg.autoRole = "Off"
	stealing, flowRunning = false, false
	if B.senduse ~= oldSend then B.senduse = oldSend end
	if B.findCooldown ~= oldCd then B.findCooldown = oldCd end
	AU.checkGK = oldCheckGK
	if oldCF then cfPacket.send = oldCF end
	pcall(setGoalCollide, true)
	pcall(stopEmote)
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	pcall(function() folder:Destroy() end)
	if G.EzeAzure == S then G.EzeAzure = nil end
	pcall(function() Library:Unload() end)
end

Library:create_notification({ name = "Eze Hub " .. VERSION .. " loaded - RightControl to toggle", duration = 4 })
