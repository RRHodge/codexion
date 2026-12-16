/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   run.c                                              :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: rarabeto <rarabeto@student.42antananarivo  +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/12/05 20:15:30 by rarabeto          #+#    #+#             */
/*   Updated: 2026/12/09 12:00:00 by rarabeto         ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

static void	set_start_times(t_sim *sim)
{
	int	i;

	sim->start_time = get_time_ms();
	i = 0;
	while (i < sim->params.nb_coders)
	{
		sim->coders[i].last_compile_start = sim->start_time;
		i++;
	}
}

void	join_coders(t_sim *sim, int n)
{
	int	i;

	i = 0;
	while (i < n)
	{
		pthread_join(sim->coders[i].thread, NULL);
		i++;
	}
}

static int	start_coders(t_sim *sim)
{
	int	i;

	i = 0;
	while (i < sim->params.nb_coders)
	{
		if (pthread_create(&sim->coders[i].thread, NULL,
				coder_routine, &sim->coders[i]) != 0)
		{
			set_stop(sim);
			wake_all(sim);
			join_coders(sim, i);
			return (0);
		}
		i++;
	}
	return (1);
}

int	start_simulation(t_sim *sim)
{
	set_start_times(sim);
	if (!start_coders(sim))
		return (0);
	if (pthread_create(&sim->monitor, NULL, monitor_routine, sim) != 0)
	{
		set_stop(sim);
		wake_all(sim);
		join_coders(sim, sim->params.nb_coders);
		return (0);
	}
	return (1);
}

void	join_simulation(t_sim *sim)
{
	pthread_join(sim->monitor, NULL);
	join_coders(sim, sim->params.nb_coders);
}
