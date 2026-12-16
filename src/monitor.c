/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   monitor.c                                          :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: rarabeto <rarabeto@student.42antananarivo  +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/12/05 20:13:23 by rarabeto          #+#    #+#             */
/*   Updated: 2026/12/09 12:00:00 by rarabeto         ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

static int	find_burnout(t_sim *sim)
{
	int		i;
	int		nb;
	long	last;

	i = 0;
	while (i < sim->params.nb_coders)
	{
		pthread_mutex_lock(&sim->coders[i].mutex);
		last = sim->coders[i].last_compile_start;
		nb = sim->coders[i].nb_compiles;
		pthread_mutex_unlock(&sim->coders[i].mutex);
		if (nb < sim->params.nb_compiles_required
			&& get_time_ms() - last >= sim->params.time_to_burnout)
			return (sim->coders[i].id);
		i++;
	}
	return (0);
}

static int	all_done(t_sim *sim)
{
	int	i;
	int	nb;

	i = 0;
	while (i < sim->params.nb_coders)
	{
		pthread_mutex_lock(&sim->coders[i].mutex);
		nb = sim->coders[i].nb_compiles;
		pthread_mutex_unlock(&sim->coders[i].mutex);
		if (nb < sim->params.nb_compiles_required)
			return (0);
		i++;
	}
	return (1);
}

void	*monitor_routine(void *arg)
{
	t_sim	*sim;
	int		id;

	sim = arg;
	while (!is_stopped(sim))
	{
		if (all_done(sim))
		{
			set_stop(sim);
			break ;
		}
		id = find_burnout(sim);
		if (id)
		{
			log_burnout(sim, id);
			break ;
		}
		usleep(500);
	}
	wake_all(sim);
	return (NULL);
}
