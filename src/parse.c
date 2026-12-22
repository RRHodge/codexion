/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   parse.c                                            :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: rarabeto <rarabeto@student.42antananarivo  +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/12/05 20:13:05 by rarabeto          #+#    #+#             */
/*   Updated: 2026/12/17 10:32:18 by rarabeto         ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

static int	parse_uint(const char *s, int *out)
{
	long	n;
	int		i;

	if (!s || !s[0])
		return (0);
	n = 0;
	i = 0;
	while (s[i])
	{
		if (s[i] < '0' || s[i] > '9')
			return (0);
		n = n * 10 + (s[i] - '0');
		if (n > INT_MAX)
			return (0);
		i++;
	}
	*out = (int)n;
	return (1);
}

static int	parse_scheduler(const char *s, int *out)
{
	if (strcmp(s, "fifo") == 0)
		*out = POLICY_FIFO;
	else if (strcmp(s, "edf") == 0)
		*out = POLICY_EDF;
	else
		return (0);
	return (1);
}

static int	parse_numbers(char **argv, t_params *p)
{
	int	ok;

	ok = parse_uint(argv[1], &p->nb_coders);
	ok = ok && parse_uint(argv[2], &p->time_to_burnout);
	ok = ok && parse_uint(argv[3], &p->time_to_compile);
	ok = ok && parse_uint(argv[4], &p->time_to_debug);
	ok = ok && parse_uint(argv[5], &p->time_to_refactor);
	ok = ok && parse_uint(argv[6], &p->nb_compiles_required);
	ok = ok && parse_uint(argv[7], &p->dongle_cooldown);
	return (ok);
}

static int	check_ranges(t_params *p)
{
	if (p->nb_coders < 1 || p->time_to_burnout < 1)
		return (0);
	if (p->time_to_compile < 1)
		return (0);
	return (1);
}

int	parse_args(int argc, char **argv, t_params *p)
{
	if (argc != 9)
	{
		put_err(USAGE_A);
		put_err(USAGE_B);
		put_err(USAGE_C);
		put_err(USAGE_D);
		return (0);
	}
	if (!parse_numbers(argv, p) || !parse_scheduler(argv[8], &p->scheduler))
	{
		put_err("Error: invalid argument\n");
		return (0);
	}
	if (!check_ranges(p))
	{
		put_err("Error: value out of range\n");
		return (0);
	}
	return (1);
}
