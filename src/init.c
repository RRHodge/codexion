/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   init.c                                             :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: rarabeto <rarabeto@student.42antananarivo  +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/12/05 20:14:24 by rarabeto          #+#    #+#             */
/*   Updated: 2026/12/09 12:00:00 by rarabeto         ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

static void	destroy_dongles(t_dongle *dongles, int n)
{
	int	i;

	i = 0;
	while (i < n)
	{
		dongle_destroy(&dongles[i]);
		i++;
	}
	free(dongles);
}

static int	init_dongles(t_sim *sim)
{
	int	i;

	sim->dongles = malloc(sizeof(t_dongle) * sim->params.nb_coders);
	if (!sim->dongles)
		return (0);
	i = 0;
	while (i < sim->params.nb_coders)
	{
		if (!dongle_init(&sim->dongles[i]))
		{
			destroy_dongles(sim->dongles, i);
			sim->dongles = NULL;
			return (0);
		}
		i++;
	}
	return (1);
}

static int	init_mutexes(t_sim *sim)
{
	if (pthread_mutex_init(&sim->stop_mutex, NULL) != 0)
		return (0);
	if (pthread_mutex_init(&sim->log_mutex, NULL) != 0)
	{
		pthread_mutex_destroy(&sim->stop_mutex);
		return (0);
	}
	if (pthread_mutex_init(&sim->ticket_mutex, NULL) != 0)
	{
		pthread_mutex_destroy(&sim->log_mutex);
		pthread_mutex_destroy(&sim->stop_mutex);
		return (0);
	}
	return (1);
}

int	sim_init(t_sim *sim, t_params *params)
{
	sim->params = *params;
	sim->stop = 0;
	sim->next_ticket = 0;
	sim->dongles = NULL;
	sim->coders = NULL;
	if (!init_mutexes(sim))
		return (0);
	if (!init_dongles(sim) || !init_coders(sim))
	{
		sim_destroy(sim);
		return (0);
	}
	sim->start_time = get_time_ms();
	return (1);
}

void	sim_destroy(t_sim *sim)
{
	if (sim->coders)
		destroy_coders(sim->coders, sim->params.nb_coders);
	sim->coders = NULL;
	if (sim->dongles)
		destroy_dongles(sim->dongles, sim->params.nb_coders);
	sim->dongles = NULL;
	pthread_mutex_destroy(&sim->stop_mutex);
	pthread_mutex_destroy(&sim->log_mutex);
	pthread_mutex_destroy(&sim->ticket_mutex);
}
